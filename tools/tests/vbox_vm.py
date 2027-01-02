#!/usr/bin/env python3
"""A built image in VirtualBox: python3 -B tools/tests/vbox_vm.py build/calicos-REV.raw [names] [--prepare] [--keep]

Seven machines without a window, two at a time, about three and a half minutes (see MACHINES). Each starts a copy of the image;
CalicOS runs checks in it and writes the results to its disk, which are read after the machine is off. The
mouse and the keyboard are moved and typed from outside. --prepare only makes the disks and starts nothing;
the next run with the same image uses them. --keep leaves the disks. Logs and pictures: build/vbox/NAME.

VirtualBox and QEMU with KVM can't share this computer: with a qemu-system process running it stops with exit
code 3, also when one turns up in between. Exit code 0: all passed, 1: something failed, 2: no set-up.

A disk of the test is a file, and CalicOS tells the disk to write everything out after each write. VirtualBox then
waits for the real disk under the file, 0.05 s and more each time on one with turning plates. So all machines but
"uefi-one" have VirtualBox leave that out (IgnoreFlushAsync); the line "disk-write" says how long 700 KB took.
times.txt: when each line of the serial port came, in seconds.

The machines have a VirtualBox folder of their own (build/vbox/home), so the settings and machines of the person
who runs this are not touched. Network: only NAT. Sound goes nowhere. All machines are called calicos-agent-NAME.
"""
import fcntl
import hashlib
import os
import re
import shutil
import signal
import struct
import subprocess
import sys
import threading
import time
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
sys.path[:0] = [str(ROOT), str(ROOT / "tools/qemu"), str(ROOT / "tools")]
from tools.tests import mem_vm, ring3_vm, slot_vm as sv  # noqa: E402
import smoke  # noqa: E402
import smoke_checks as checks  # noqa: E402
from desktop import is_desktop  # noqa: E402

WORK = ROOT / "build/vbox"
PREFIX = "calicos-agent-"
ENV = dict(os.environ, VBOX_USER_HOME=str(WORK / "home"), VBOX_IPC_SOCKETID="calicos-agent", MTOOLS_SKIP_CHECK="1")
NAMELESS = 64           # Clusters of 2 KB. BootLog.TXT has 10
VDI_HEAD = 2 << 20      # A VDI file of fixed size: 2 MB, then the disk as it is
DIR = "::/Home/VBox/"
TYPED = 'FileWrite("~/Ring3/Files/CommandLine/Typed.TXT","typed",5);'  # Where the usual terminal writes without a question

# firmware, disk, MB of memory, processors, how it restarts (None: it doesn't), and what else is different
MACHINES = {
    "uefi-sata": ("efi64", "sata", 4096, 2, "Reboot", {"full": True}),
    "bios-sata": ("bios", "sata", 2048, 1, "off and on", {"nic": "Am79C973", "sound": "ac97"}),
    "uefi-nvme": ("efi64", "nvme", 2048, 4, "off and on", {}),
    "bios-4g": ("bios", "sata", 4096, 4, None, {}),
    "uefi-one": ("efi64", "sata", 2048, 1, None, {"nic": "virtio", "sound": "ac97", "flush": True}),
    # The image as it is, as a USB stick, with a USB keyboard and mouse
    "uefi-usb": ("efi64", "usb", 2048, 2, None, {}),
    "bios-nvme": ("bios", "nvme", 2048, 2, None, {}),
}
BUS = {"sata": "SATA/AHCI", "nvme": "NVMe", "usb": "USB"}
stop = threading.Event()
other_vm = threading.Event()

# ---- what runs in CalicOS -------------------------------------------------------------------

# Loaded in the Adam task while the system starts. The results also go to a file, whole each time.
BEGIN = checks.PRELUDE.replace("U0 SmSerial(", '''U8 *sm_log=CAlloc(65536),*sm_file="C:/Home/VBox/Log1.TXT";
Bool sm_again=FALSE,sm_hold=FALSE;	//sm_hold: not to the file now, that can take seconds
if (FileFind("C:/Home/VBox/Keep.BIN")) {
  sm_again=TRUE;
  sm_file="C:/Home/VBox/Log2.TXT";
}
U0 SmSerial(''', 1).replace("  Free(b);\n}", '''  if (StrLen(sm_log)+StrLen(b)<65000) CatPrint(sm_log,"%s",b);
  Free(b);
  if (!sm_hold) FileWrite(sm_file,sm_log,StrLen(sm_log));
}''', 1) + r'''
U0 VbSay(U8 *name,Bool ok,U8 *why)
{
  if (ok) SmSerial("SMOKE|PASS|%s\n",name);
  else SmSerial("SMOKE|FAIL|%s|%s\n",name,why);
}
U0 VbSave(U8 *name,U8 *st)
{
  U8 *f=MStrPrint("C:/Home/VBox/%s%d.TXT",name,1+sm_again);
  FileWrite(f,st,StrLen(st));
  Free(f);
}
U0 VbDone()
{//The host switches off when it reads SAVED, so the results must be on the disk before
  SmSerial("SMOKE|DONE\n");
  sm_hold=TRUE;
  SmSerial("VBOX|SAVED\n");
}
U0 VbKept()
{
  SmBytes("C:/Home/VBox/Keep.BIN",700000,5);
}
U0 VbMain(I64)
{
  I64 i,x,y;
  Bool moved=FALSE,down=FALSE,typed=FALSE,term=FALSE;
  CTask *front;
  F64 t0;
  U8 *st;
  for (i=0;i<1000 && !desktop_drawn;i++) Sleep(100);
  Sleep(2500);
  st=SysLogTxt;
  VbSave("Sys",st);
  Free(st);
  if (gr_boot[2]) VbSave("Boot",gr_boot[2]);
  st=DocSave(DocPut(adam_task));	//What the drivers and the network said while they were loaded
  VbSave("Adam",st);
  Free(st);
  VbSay("desktop-says-ready",desktop_drawn,"not drawn");
  x=ms.pos.x;	//Before the host is told: it begins at once
  y=ms.pos.y;
  sm_hold=!sm_again;
  SmSerial("VBOX|DESKTOP\n");
  if (sm_again) {
    SmRun("kept-after-restart",&VbKept);
    VbDone;
    return;
  }
  t0=tS;
  for (i=0;tS-t0<45 && !typed;i++) {	//The host moves the mouse, clicks and types now
    if (AbsI64(ms.pos.x-x)>20 && AbsI64(ms.pos.y-y)>20) moved=TRUE;
    if (ms.lb && !down) {
      down=TRUE;
      SmSerial("VBOX|CLICK|%d,%d\n",ms.pos.x,ms.pos.y);
    }
    front=sys_focus_task;
    if (!term && TaskValidate(front) && Bt(&front->task_flags,TASKf_CMD_LINE_PMT) &&
	  !StrCmp(front->task_title,"Calico C Shell")) {
      term=TRUE;
      SmSerial("VBOX|TERMINAL|%d\n",ToI64((tS-t0)*1000));
    }
    if (!(i%50)) typed=FileFind("~/Ring3/Files/CommandLine/Typed.TXT");
    Sleep(10);
  }
  sm_hold=FALSE;
  SmSerial("VBOX|LOOKED|%d times in %d ms, pointer from %d,%d to %d,%d\n",i,ToI64((tS-t0)*1000),x,y,ms.pos.x,ms.pos.y);
  VbSay("mouse-moves",moved,"the pointer stayed where it was");
  VbSay("mouse-button",down,"no click arrived");
  VbSay("keyboard",typed,"what was typed into a terminal didn't arrive");
  User("#include \"C:/Home/VBox/Run\";\n");
}
Spawn(&VbMain,NULL,"VBox test");
'''

# These two name things of the drivers and the network, so they are compiled only when they run
NET = r'''U0 VbNet()
{
  U8 st[64];
  I64 i;
  for (i=0;i<250 && !net.up;i++) Sleep(100);
  SmNeed(net.hw!=NULL,"no driver took the card");
  SmNeed(net.up,"no address after 25 s");
  SmSerial("VBOX|NET|%s, address %s\n",net.hw->driver->name,NetIPSt(st,net.ip));
  SmNeed(net.ip>>8==0x0A0002,"the address isn't from VirtualBox's NAT");
  SmNeed(NetARP(net.gate)!=0,"the gateway doesn't answer");
}
VbNet;
'''
SOUND = r'''U0 VbSound()
{
  I64 v,n;
  SmNeed(sound_dev!=NULL,"no sound card found");
  n=sound_blks;
  v=SoundTone(440.0);
  Sleep(1000);
  SoundOff(v);
  n=sound_blks-n;
  SmSerial("VBOX|SOUND|%s, %d blocks in a second\n",sound_dev->driver->name,n);
  SmNeed(n>5,"the card took only %d blocks in a second",n);
}
VbSound;
'''
BUS_CHECK = r'''
  U8 model[41];
  SmNeed(!StrCmp(DiskBus(Let2Drv('C')->bd,model),"BUS"),"C: is on another kind of disk");
'''
CPUS = r'''
  I64 i,j;
  SmNeed(mp_cnt==COUNT,"%d processors in use",mp_cnt);
  MemSet(vb_ran,0,sizeof(vb_ran));
  for (i=1;i<mp_cnt;i++) JobQue(&VbCpu,i,i);
  for (i=1;i<mp_cnt;i++) {
    for (j=0;j<200 && !vb_ran[i];j++) Sleep(10);
    SmNeed(vb_ran[i]==i+1,"processor %d did no work",i);
  }
'''
MEMORY = r'''
  I64 high=0;
  if (sys_high_bp) high=sys_high_bp->alloced_u8s>>20;
  SmSerial("VBOX|MEM|%d %d\n",sys_code_bp->alloced_u8s>>20,high);
'''
KEEP = 'F64 t0=tS;\n  SmPut("C:/Home/VBox/Keep.BIN",700000,5);\n  SmSerial("VBOX|DISK|700 KB in %d ms\\n",ToI64((tS-t0)*1000));\n  SmBytes("C:/Home/VBox/Keep.BIN",700000,5);'
FULL = [("efi-hello", checks.EFI_HELLO), ("efi-reject", checks.EFI_REJECT), ("window-title", checks.TITLE),
        ("text-in-front", checks.TEXT_FRONT), ("console", checks.CONSOLE), ("fat-names", checks.FAT_NAMES),
        ("fat-read-fails", checks.FAT_READ_FAILS), ("percent-names", checks.PERCENT_NAMES),
        ("memrep", checks.MEMREP), ("drvrep", checks.DRVREP)]
SOME_R3 = ("Basic", "Peek")  # A program that must work, and one that must be stopped


def guest_checks(name):
    _, disk, _, cpus, _, extra = MACHINES[name]
    return [("start-up-parts", checks.STARTUP), ("disk-kind", BUS_CHECK.replace("BUS", BUS[disk])),
            ("files", checks.FILES_C), ("cdrv-size", checks.CDRV_SIZE), ("processors", CPUS.replace("COUNT", str(cpus))),
            ("memory-size", MEMORY), ("network", 'ExeFile("C:/Home/VBox/Net.HC");'),
            ("sound", 'ExeFile("C:/Home/VBox/Sound.HC");')] + FULL*bool(extra.get("full")) + [("disk-write", KEEP)]


def guest_run(name):
    """What the user task runs: the checks, then ring 3, on the first machine everything."""
    full = MACHINES[name][5].get("full")
    todo = guest_checks(name)
    out = ["I64 vb_ran[256];\nI64 VbCpu(I64 i)\n{\n  if (Gs->num==i) vb_ran[i]=i+1;\n  return 0;\n}\n"]
    out += [f"U0 SmCheck{i}()\n{{\n  {body.strip()}\n}}\n" for i, (_, body) in enumerate(todo)]
    out += [f'SmRun("{n}",&SmCheck{i});\n' for i, (n, _) in enumerate(todo)]
    out.append(ring3_vm.RUN)
    for n in ring3_vm.CASES if full else SOME_R3:
        out.append(f'SmSerial("VBOX|R3|{n}\\n");\nR3One("{n}");\n')
    if full:
        out.append('#include "::/System/Ring3/R3Test"\nR3TestEvery;\nU8 *r3_txt=DocSave(DocPut);\n'
                   'FileWrite("::/Home/R3/OLD.TXT",r3_txt,StrLen(r3_txt));\nSmSerial("VBOX|MEMTEST\\n");\n'
                   'Adam("#include \\"::/Home/TestMem\\";");\nI64 vb_i;\n'
                   'for (vb_i=0;vb_i<120 && !FileFind("::/Logs/Mem.TXT");vb_i++) Sleep(500);\nSleep(500);\n')
    out.append("VbDone;\n")
    if MACHINES[name][4] == "Reboot":
        out.append("Sleep(1500);\nReboot;\n")
    return "".join(out) + ";\n"


# ---- the disks ------------------------------------------------------------------------------

def make_disk(image, name, folder):
    """A copy of the image with the checks on it, as a VirtualBox disk."""
    raw, vdi = folder / "disk.raw", folder / "disk.vdi"
    disk = MACHINES[name][1]
    if disk == "usb":
        shutil.copyfile(image, raw)     # as it is, the kernels say USB
    else:
        sv.tagged(image, raw)
    if disk == "nvme":
        data = raw.read_bytes()
        with raw.open("r+b") as f:
            for base, count in ((sv.C, 307200), (sv.ESP, 65536)):
                at = data.find(b"CALICOS-DEV-SATA", base*512, (base + count)*512)
                while at >= 0:
                    f.seek(at)
                    f.write(b"CALICOS-DEV-NVME")
                    at = data.find(b"CALICOS-DEV-SATA", at + 16, (base + count)*512)
    c = f"{raw}@@{sv.C*512}"

    def put(text, to):
        sv.run("mcopy", "-o", "-i", c, "-", to, data=text if isinstance(text, bytes) else text.encode("latin-1"))

    sv.run("mmd", "-i", c, "::/Home/R3", "::/Home/VBox")
    ring3_vm.put_cases(c)
    put(BEGIN, DIR + "Begin.HC")
    put(NET, DIR + "Net.HC")
    put(SOUND, DIR + "Sound.HC")
    put(guest_run(name), DIR + "Run.HC")
    put(mem_vm.TASK, "::/Home/TestMem.HC")
    once = sv.run("mtype", "-i", c, "::/System/StartUp/Once.HC")
    if once.count(ring3_vm.AFTER) != 1:
        raise RuntimeError("Once.HC has changed: no place for the test")
    put(once.replace(ring3_vm.AFTER, b'    Adam("#include \\"C:/Home/VBox/Begin\\";");\n' + ring3_vm.AFTER),
        "::/System/StartUp/Once.HC")
    vbox("convertfromraw", raw, vdi, "--format", "VDI", "--variant", "Fixed")
    raw.unlink()
    with vdi.open("rb") as f:
        head = f.read(512)
    if struct.unpack_from("<I", head, 0x158)[0] != VDI_HEAD:
        raise RuntimeError("the disk doesn't begin where it should in the VDI file")
    return vdi


# ---- the machines ---------------------------------------------------------------------------

def vbox(*args, ok=True, limit=120):
    r = subprocess.run(["VBoxManage", *map(str, args)], capture_output=True, env=ENV, timeout=limit)
    if ok and r.returncode:
        raise RuntimeError(f"VBoxManage {args[0]}: {r.stderr.decode(errors='replace').strip()[-400:]}")
    return r.stdout.decode(errors="replace")


def qemu_runs():
    for p in Path("/proc").glob("[0-9]*/comm"):
        try:
            if p.read_text().startswith("qemu-system"):
                return p.parent.name
        except OSError:
            pass
    return None


class Machine:
    def __init__(self, name, folder, vdi):
        firmware, disk, memory, cpus, _, extra = MACHINES[name]
        self.name, self.folder, self.vdi, self.starts = PREFIX + name, folder, vdi, 0
        usb = disk == "usb"
        shutil.rmtree(folder / "vm", ignore_errors=True)    # of a run that was cut off
        vbox("createvm", "--name", self.name, "--ostype", "Other_64", "--basefolder", folder / "vm", "--register")
        vbox("modifyvm", self.name, "--memory", memory, "--cpus", cpus, "--firmware", firmware, "--ioapic", "on",
             "--vram", 16, "--nic1", "nat", "--nic-type1", extra.get("nic", "82540EM"),
             "--audio-driver", "null", "--audio-enabled", "on", "--audio-out", "on",
             "--audio-controller", extra.get("sound", "hda"), "--boot1", "disk", "--boot2", "none", "--boot3", "none",
             *(("--usb-xhci", "on", "--mouse", "usb", "--keyboard", "usb") if usb else
               ("--mouse", "ps2", "--keyboard", "ps2")))
        kind = {"sata": ("--add", "sata"), "nvme": ("--add", "pcie", "--controller", "NVMe", "--bootable", "on"),
                "usb": ("--add", "usb")}[disk]
        vbox("storagectl", self.name, "--name", "Disk", *kind)
        vbox("storageattach", self.name, "--storagectl", "Disk", "--port", 0, "--device", 0, "--type", "hdd",
             "--medium", vdi)
        if disk != "usb" and not extra.get("flush"):
            device = {"sata": "ahci", "nvme": "nvme"}[disk]
            for kind in ("IgnoreFlush", "IgnoreFlushAsync"):    # VirtualBox itself leaves out only the first
                vbox("setextradata", self.name, f"VBoxInternal/Devices/{device}/0/LUN#0/Config/{kind}", 1)

    def start(self):
        self.starts += 1
        self.began, self.noted = time.monotonic(), 0
        self.port = self.folder / f"serial{self.starts}.txt"
        self.port.unlink(missing_ok=True)
        vbox("modifyvm", self.name, "--uart1", "0x3F8", 4, "--uart-mode1", "file", self.port)
        if qemu_runs():
            other_vm.set()
            raise RuntimeError("a QEMU machine has been started")
        vbox("startvm", self.name, "--type", "headless")

    def state(self):
        got = re.search(r'^VMState="(.*)"', vbox("showvminfo", self.name, "--machinereadable"), re.M)
        return got[1] if got else "unknown"

    def serial(self):
        return self.port.read_text("latin-1") if self.port.exists() else ""

    def picture(self, to):
        path = self.folder / f"{to}.png"
        vbox("controlvm", self.name, "screenshotpng", path, ok=False)
        try:
            with Image.open(path) as im:
                return im.convert("RGB")
        except (OSError, SyntaxError, ValueError):
            return None

    def off(self):
        vbox("controlvm", self.name, "poweroff", ok=False)
        for _ in range(60):
            if self.state() in ("poweroff", "aborted"):
                time.sleep(1)       # VirtualBox lets go of the machine a moment later
                return
            time.sleep(0.5)
        raise RuntimeError("the machine doesn't go off")

    def codes(self, *codes):
        vbox("controlvm", self.name, "keyboardputscancode", *codes)
        time.sleep(0.4)

    def type(self, text):
        for i in range(0, len(text), 6):
            vbox("controlvm", self.name, "keyboardputstring", text[i:i + 6])
            time.sleep(0.15)
        self.codes("1c", "9c")

    def mouse(self, *steps):
        r = subprocess.run([sys.executable, "-B", str(ROOT / "tools/tests/vbox_mouse.py"), self.name, *steps],
                           capture_output=True, text=True, env=ENV, timeout=30)
        if r.returncode:
            return f"the test can't move the mouse here: {(r.stderr.strip() or str(r.returncode)).splitlines()[-1]}"
        return ""

    def read(self, path):
        return sv.run("mtype", "-i", f"{self.vdi}@@{VDI_HEAD + sv.C*512}", path, ok=False)

    def remove(self):
        self.off()
        for log in (self.folder / "vm").glob("*/Logs/VBox.log"):
            shutil.copyfile(log, self.folder / "VBox.log")
        # First the disk out of the machine: --delete deletes what is in it, and C: is still to be checked
        vbox("storageattach", self.name, "--storagectl", "Disk", "--port", 0, "--device", 0, "--type", "hdd",
             "--medium", "none")
        vbox("closemedium", "disk", self.vdi, ok=False)
        vbox("unregistervm", self.name, "--delete")


def wait(vm, seconds, text, times=1, quiet=None):
    """'' once TEXT came over the serial port, else why not. quiet: seconds without anything new."""
    began = changed = looked = time.monotonic()
    size = vm.noted
    while True:
        said = vm.serial()
        now = time.monotonic()
        if len(said) != size:
            with (vm.folder / "times.txt").open("a", encoding="latin-1") as f:
                f.writelines(f"{now - vm.began:6.1f} {line}\n" for line in said[size:].splitlines() if "|" in line)
            size, changed = len(said), now
            vm.noted = size
        if said.count(text) >= times:
            return ""
        if stop.is_set():
            return "interrupted"
        last = ([x for x in said.splitlines() if "|" in x] or ["nothing"])[-1][:80]
        if quiet and now - changed > quiet:
            return f"it stands still: nothing came for {quiet} s after '{last}'"
        if now - began > seconds:
            return f"not finished after {seconds} s; the last line came {now - changed:.0f} s before: '{last}'"
        if now - looked > 3:
            looked = now
            if qemu_runs():
                other_vm.set()
                stop.set()
            state = vm.state()
            if state != "running":
                return f"the machine is {state}"
        time.sleep(0.3)


TERMINAL = 20       # s. On an idle computer it takes less than one; a slow disk makes it longer, and that is printed


def by_hand(vm):
    """Click Start with the mouse, choose Development > Calico C Shell with the keys, type a command. '' or why the mouse can't be tried."""
    # Fast into the corner, a rest, then slowly: a slow step is one pixel, a fast one more, and the button is small
    why = vm.mouse(*["-90 60 0"]*10, *["0 0 0"]*15, *["2 -1 0"]*15, *["0 0 0"]*5, *["0 0 1"]*8, "0 0 0")
    if not why:
        wait(vm, 4, "VBOX|CLICK")
    time.sleep(0.7)
    vm.picture("start-menu")
    if "VBOX|CLICK" not in vm.serial():
        vm.codes("39", "b9")        # Space opens the menu too
    for key in (("e0", "50", "e0", "d0"), ("e0", "50", "e0", "d0"), ("e0", "4d", "e0", "cd"), ("e0", "50", "e0", "d0"), ("1c", "9c")):
        vm.codes(*key)
    began = time.monotonic()
    late = wait(vm, TERMINAL, "VBOX|TERMINAL")  # What is typed before its prompt is there goes nowhere
    vm.terminal = f"no terminal after {TERMINAL} s" if late else f"the terminal was there {time.monotonic() - began:.1f} s after its key"
    time.sleep(0.5)
    vm.type(TYPED)
    return why


def start_up_errors(text):
    """The lines that report an error. Not one: a name with ERROR in it (BS_ERROR), and the place that the compiler
    adds to a warning: LexWarn writes it with AdamErr, so 'ERROR: file,line' and nothing else follows the warning."""
    place = re.compile(r"(WARNING:.*?)(?:\$[A-Z]+(?:,\d+)?\$)*ERROR:(?:\$[A-Z]+(?:,\d+)?\$)*\s*[A-Z:]*:?/[^\s,$]+,\d+\s*$")
    return [x for x in text.splitlines()
            if re.search(r"Compile error|(?<![A-Za-z_])ERROR(?![A-Za-z_])|Except:|FAILED|Fault", place.sub(r"\1", x))]


def memory_filled(said, memory):
    """The numbers of mem_vm.py's task, with the limits mem_vm.py has for 4 GB."""
    got = [int(x) for x in said.split()[:-1]]  # The last one, where the memory ends, is hexadecimal
    if len(got) != 23:
        return "FAIL", f"{len(got) + 1} numbers and not 24" if got else "no result"
    drawn, pool, count, past, bad, windows, moved, high, pieces, below, high_bad, cache, r3, r3_bad, whole, \
        back, again, over, lost, join_us, types, split, noroom = got
    wrong = [what for what, is_so in (
        ("no desktop", not drawn), ("too few pieces", count < 300), ("damaged below 2 GB", bad),
        ("size below 2 GB", not 1900 < pool >> 20 < 2048), ("windows for devices", not 8 <= windows <= 16),
        ("memory moved", moved), ("pages with the wrong cache setting", types), ("no memory for a table", noroom), ("too little above 2 GB", high < memory - 2200 or pieces*32 < high*0.7),
        ("pieces in the wrong half", below), ("damaged above 2 GB", high_bad), ("place of the disk cache", cache < 2048),
        ("ring 3 got too little", r3 < 8), ("damaged in ring 3", r3_bad), ("freed pieces not joined", not whole),
        ("a refused request isn't given back", (back, again, over) != (1, 1, 1) or lost > 8)) if is_so]
    text = f"{pool >> 20} + {high} MB, {bad + high_bad} damaged, {windows} windows, ring 3 got {r3} x 128 MB, joining {join_us} us"
    return "FAIL" if wrong else "PASS", (", ".join(wrong) + ": " if wrong else "") + text


def judge(vm, name, rows):
    """What the guest wrote to its disk. The machine is off."""
    _, _, memory, _, again, extra = MACHINES[name]
    log = [vm.read(DIR + f"Log{i}.TXT").decode("latin-1") for i in (1, 2)]
    (vm.folder / "results.txt").write_text(log[0] + log[1])
    results, info = {}, {}
    for text in log:
        results.update(smoke.parse(text)[1])
        info.update(m.groups() for m in re.finditer(r"^VBOX\|(NET|SOUND|MEM|DISK|LOOKED)\|(.*)$", text, re.M))
    names = ["desktop-says-ready", "mouse-moves", "mouse-button", "keyboard"] + [n for n, _ in guest_checks(name)]
    for n in names + ["kept-after-restart"]*bool(again):
        ok, why = results.get(n, (False, "no result"))
        detail = {"network": info.get("NET", ""), "sound": info.get("SOUND", ""), "disk-write": info.get("DISK", ""),
                  "mouse-moves": info.get("LOOKED", ""), "keyboard": vm.terminal}.get(n, "")
        if n == "memory-size" and ok:
            low, high = map(int, info["MEM"].split())
            ok = low >= memory*0.4 if memory < 4096 else low >= 1800 and high >= 1000
            detail = f"{low} MB below 2 GB, {high} MB above"
        if n == "keyboard" and why:
            why += f" ({vm.terminal})"
        rows.append((n, "PASS" if ok else "FAIL", why or detail))
    if again:
        whole = vm.read(DIR + "Keep.BIN") == bytes((i + 5) & 255 for i in range(700000))
        rows.append(("disk-from-outside", "PASS" if whole else "FAIL", "" if whole else "Keep.BIN is wrong"))
    said = b"\n".join(vm.read(DIR + f"{kind}{i}.TXT") for i in (1, 2) for kind in ("Sys", "Boot", "Adam"))
    (vm.folder / "startup.txt").write_bytes(said)
    bad = start_up_errors(said.decode("latin-1"))
    rows.append(("no-start-up-errors", "FAIL" if bad or len(said) < 1000 else "PASS",
                 bad[0].strip()[:150] if bad else "" if len(said) >= 1000 else "the start-up output is missing"))
    wrong, cases = [], list(ring3_vm.CASES) if extra.get("full") else SOME_R3
    for n in cases:
        want, there, gone = ring3_vm.CASES[n]
        out = vm.read(f"::/Home/R3/{n}.TXT").decode("latin-1")
        if not (out.startswith(f"result {want}\n") and there in out and gone not in out):
            wrong.append(n)
            (vm.folder / f"ring3-{n}.txt").write_text(out)
    if vm.read("::/Home/R3/RING0.TXT"):
        wrong.append("a program ran in the compiler")
    rows.append(("ring3", "FAIL" if wrong else "PASS", "wrong: " + ", ".join(wrong) if wrong else f"{len(cases)} programs"))
    if extra.get("full"):
        old = vm.read("::/Home/R3/OLD.TXT").decode("latin-1")
        (vm.folder / "ring3-machine-code.txt").write_text(old)
        rows.append(("ring3-machine-code", "PASS" if "every test done" in old and "FAIL" not in old else "FAIL",
                     f"{old.count(' ok ')} tests"))
        rows.append(("memory-filled", *memory_filled(vm.read("::/Logs/Mem.TXT"), memory)))


def test(image, name, folder, results):
    rows, vm, began = [], None, time.monotonic()
    firmware, disk, _, _, again, _ = MACHINES[name]
    results[name] = rows
    try:
        vdi = folder / "disk.vdi"
        if not vdi.exists():
            make_disk(image, name, folder)
        vm = Machine(name, folder, vdi)
        vm.start()
        why = wait(vm, 10, "VBOX|DESKTOP")
        log = "".join(p.read_text("latin-1") for p in (folder / "vm").glob("*/Logs/VBox.log"))
        no_start = name == "bios-nvme" and "Boot from Hard Disk 0 failed" in log and "SMOKE|" not in vm.serial()
        if why and not no_start:
            why = wait(vm, 100, "VBOX|DESKTOP")
        im = vm.picture("desktop")
        if why:
            if no_start:
                rows.append(("start", "NOT TESTED", "VirtualBox's BIOS can't start from an NVMe disk; CalicOS was never read"))
            else:
                rows.append(("start", "FAIL", why))
            return
        rows.append(("desktop-picture", "PASS" if im and is_desktop(im) else "FAIL", "" if im else "no picture"))
        cant = by_hand(vm)
        why = wait(vm, 170, "VBOX|SAVED", quiet=70)
        if why:
            vm.picture("end")
            rows.append(("checks-finished", "FAIL", why))
        elif again:
            if again == "Reboot":
                why = wait(vm, 100, "VBOX|SAVED", 2)
            else:
                vm.off()
                vm.start()
                why = wait(vm, 100, "VBOX|SAVED")
            im = vm.picture("desktop-again")
            rows.append((f"restart ({again})", "FAIL" if why or not im or not is_desktop(im) else "PASS", why))
        vm.off()
        judge(vm, name, rows)
        if cant:
            rows[:] = [(n, "NOT TESTED", cant) if n.startswith("mouse-") else (n, s, w) for n, s, w in rows]
    except Exception as error:  # one broken machine must not lose the others' results
        rows.append(("test", "FAIL", repr(error)))
    finally:
        if vm:
            try:
                vm.remove()
            except (RuntimeError, OSError, subprocess.SubprocessError) as error:
                rows.append(("clean-up", "FAIL", repr(error)))
        print(f"-- {name}: {firmware}, {disk} ({time.monotonic() - began:.0f} s)")
        for n, state, why in rows:
            print(f"  {state:10} {n}{': ' + why if why else ''}")
        sys.stdout.flush()


def nameless(part):
    """The chains of clusters that no name leads to: how long each is. None: one of them has no end"""
    b = part.read_bytes()
    table, size = struct.unpack_from("<H", b, 14)[0]*512, struct.unpack_from("<I", b, 36)[0]*512
    links = [x & 0xFFFFFFF for x in struct.unpack_from(f"<{size//4}I", b, table)]
    data, step, seen = table + b[16]*size, b[13]*512, set()

    def chain(c):
        out = []
        while 2 <= c < len(links) and c not in seen:
            seen.add(c)
            out.append(c)
            c = links[c]
        return out if c >= 0xFFFFFF8 else None

    def folder(c):
        for e in (b[at:at + 32] for c in chain(c) or () for at in range(data + (c - 2)*step, data + (c - 1)*step, 32)):
            if not e[0]:
                return
            first = struct.unpack_from("<H", e, 26)[0] | struct.unpack_from("<H", e, 20)[0] << 16
            if e[0] not in b"\xe5." and not e[11] & 8:
                folder(first) if e[11] & 16 else chain(first)
    folder(struct.unpack_from("<I", b, 44)[0])
    left = {c for c, to in enumerate(links) if c > 1 and to and to != 0xFFFFFF7} - seen
    chains = [chain(c) for c in sorted(left - {links[c] for c in left})]
    return None if None in chains or left - seen else [len(c) for c in chains]


def fat_errors(path, start):
    """(What fsck.fat says about C: in a disk file, a remark). The machine is switched off while it runs, so it may have
    been saving: BootLog.TXT is written again every 10 seconds when CalicOS runs from a stick. A new file has no name
    until all of it is written, and the one it replaces has none until its clusters are free. So two chains without a
    name are right, as long as such a file is. Any more, or anything else that fsck.fat finds, is a fault."""
    part = WORK / "part.img"
    with path.open("rb") as f, part.open("wb") as g:
        f.seek(start + sv.C*512)
        g.write(f.read(307200*512))
    r = subprocess.run(["fsck.fat", "-n", str(part)], capture_output=True, text=True, timeout=120)
    # The boot sector's copy differs in the built image too, and that alone isn't an error for fsck.fat
    said = re.sub(r"There are differences between boot sector.*?Not automatically fixing this\.\n", "", r.stdout, flags=re.S)
    lines = [x for x in said.splitlines()[1:-1] if x and not x.startswith(("Free cluster summary uninit", "Leaving filesystem unch"))]
    why = "" if not r.returncode else " / ".join(lines[:5]) or "fsck.fat found something"
    if why and len(lines) == 1 and re.fullmatch(r"Reclaimed \d+ unused clusters? \(\d+ bytes\)\.?", lines[0]):
        chains = nameless(part)
        if chains and len(chains) <= 2 and sum(chains) <= NAMELESS:
            return "", f"switched off while saving: {' and '.join(map(str, chains))} clusters have no name"
        why += f" Chains without a name: {chains}"
    part.unlink()
    return why, ""


def clean():
    """Machines of an earlier run that was cut off."""
    for name in re.findall(r'^"(.*)" \{', vbox("list", "vms", ok=False), re.M):
        if name.startswith(PREFIX):
            vbox("controlvm", name, "poweroff", ok=False)
            time.sleep(2)
            vbox("unregistervm", name, "--delete", ok=False)


def main():
    args = [a for a in sys.argv[1:] if a[:2] != "--"]
    flags = {a for a in sys.argv[1:] if a[:2] == "--"}
    names = args[1:] or list(MACHINES)
    if not args or flags - {"--prepare", "--keep"} or set(names) - set(MACHINES) or not Path(args[0]).is_file():
        print(__doc__, file=sys.stderr)
        return 2
    image = Path(args[0]).resolve()
    missing = [t for t in ("VBoxManage", "mcopy", "mtype", "mmd", "fsck.fat") if not shutil.which(t)]
    if missing:
        print("missing:", ", ".join(missing), file=sys.stderr)
        return 2
    WORK.mkdir(parents=True, exist_ok=True)
    lock = (WORK / "lock").open("w")
    try:
        fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
    except OSError:
        print("another run of this test is going on", file=sys.stderr)
        return 2
    prepare = "--prepare" in flags
    if not prepare and (pid := qemu_runs()):
        print(f"A QEMU machine is running (process {pid}). VirtualBox can't run beside it: stop it first.", file=sys.stderr)
        return 3
    for s in (signal.SIGINT, signal.SIGTERM):
        signal.signal(s, lambda *_: stop.set())
    clean()
    # Disks made earlier count only for the same image and the same checks
    cases = b"".join(f.read_bytes() for f in sorted((ROOT / "tools/tests/ring3").glob("*.HC"))) + Path(ring3_vm.__file__).read_bytes()
    same = f"{image} {image.stat().st_size} {image.stat().st_mtime_ns} "
    results, began = {}, time.monotonic()
    try:
        for name in names:
            folder = WORK / name
            ready = folder / "ready"
            text = "\0".join((*MACHINES[name][:2], BEGIN, NET, SOUND, guest_run(name))).encode("latin-1")
            stamp = same + hashlib.sha256(text + mem_vm.TASK + cases).hexdigest()
            if ready.exists() and ready.read_text() == stamp and (folder / "disk.vdi").exists():
                ready.unlink()      # one run only: the checks change the disk
                if prepare:
                    ready.write_text(stamp)
                continue
            shutil.rmtree(folder, ignore_errors=True)
            folder.mkdir()
            if stop.is_set():
                break
            make_disk(image, name, folder)
            if prepare:
                ready.write_text(stamp)
        if prepare and stop.is_set():
            print("interrupted: not every disk is ready", file=sys.stderr)
            return 1
        if prepare:
            print(f"{len(names)} disks are ready, {time.monotonic() - began:.0f} s")
            return 0
        vbox("list", "vms")  # Starts VirtualBox's service once: two first calls side by side can fail
        began = time.monotonic()
        todo, turn = list(names), threading.Lock()

        def work():
            while not stop.is_set():
                with turn:
                    if not todo:
                        return
                    name = todo.pop(0)
                test(image, name, WORK / name, results)

        jobs = [threading.Thread(target=work) for _ in range(2)]
        for j in jobs:
            j.start()
        for j in jobs:
            while j.is_alive():
                j.join(0.5)
        # All machines are off now
        for name, rows in results.items():
            why, note = fat_errors(WORK / name / "disk.vdi", VDI_HEAD) if any(s == "PASS" for _, s, _ in rows) else ("", "")
            if why:
                rows.append(("file-system", "FAIL", why))
                print(f"FAIL {name}: the file system on C: {why}")
            elif len(rows) > 1:
                rows.append(("file-system", "PASS", ""))
                print(f"PASS {name}: the file system on C:" + (" " + note if note else ""))
    finally:
        if not prepare:
            if "--keep" not in flags:
                for name in names:
                    (WORK / name / "disk.vdi").unlink(missing_ok=True)
                    (WORK / name / "disk.raw").unlink(missing_ok=True)
                    shutil.rmtree(WORK / name / "vm", ignore_errors=True)
            left = [n for n in re.findall(r'^"(.*)" \{', vbox("list", "vms", ok=False), re.M) if n.startswith(PREFIX)]
            if left:
                print("STILL THERE:", *left)
    rows = [r for v in results.values() for r in v]
    passed = sum(r[1] == "PASS" for r in rows)
    untested = sum(r[1] == "NOT TESTED" for r in rows)
    print(f"{len(rows)} checks: {passed} passed, {len(rows) - passed - untested} failed, {untested} not tested, "
          f"{time.monotonic() - began:.0f} s; logs and pictures in {WORK}")
    if other_vm.is_set():
        print("A QEMU machine was started meanwhile. These results can't be trusted.", file=sys.stderr)
        return 3
    return int(stop.is_set() or passed + untested < len(rows) or len(results) < len(names))


if __name__ == "__main__":
    sys.exit(main())
