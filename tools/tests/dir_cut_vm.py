"""Tasks that are ended while they make, delete, rename or move something: what is left on the disk?

    dir_cut_vm.py IMAGE [fat red causes-fat causes-red usb nvme ide two-fix two-part two-show]

In QEMU, on a second SATA disk. Each operation is done many times, each time in a folder of its own. A hook on the
disk's transfer function marks the task as "to be ended" after its 1st transfer, then the 2nd, and so on, and gives
the scheduler 3 ms to do it. That is what Ctrl-Alt-X, the shutdown and the end of a parent do to it on a slow disk.
After each operation the disk is copied and read here: space that nobody owns, two names for the same clusters, names
that lead to free clusters, folders whose '..' is missing or leads elsewhere, files that are neither old nor new.

causes-fat and causes-red do it with the real causes, on a disk that takes ten writes a second: Ctrl-Alt-X, the end of
the program that started the task, and "Shut down anyway".

usb, nvme and ide: some of the operations on another kind of disk. two-fix, two-part: names for the same clusters, as
build 12 and older could leave them, and what DskChk does with them. two-show: what is lost when one of such a pair is
deleted instead. It shows a loss, so it isn't in the usual series.
"""

import functools
from pathlib import Path
import re
import shutil
import struct
import subprocess
import sys
import time

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT))
from tools.tests import slot_vm as sv, storage_vm as st  # noqa: E402
st.RED_MB = 24      # The copies need more room

GUEST = st.COMMON + r'''
I64 dc_n=0,dc_cut=0,dc_op=0;	//Transfers so far, the one after which the task is to be ended
U8 dc_dir[64];
Bool dc_done=FALSE;
Bool (*dc_real)(U8 *buf,I64 blk,I64 cnt,Bool wr);
Bool DcXfer(U8 *buf,I64 blk,I64 cnt,Bool wr)
{
  Bool r=(*dc_real)(buf,blk,cnt,wr);
  if (!StrCmp(Fs->task_name,"Cutter")) {
    if (++dc_n==dc_cut) {
      LBts(&Fs->task_flags,TASKf_KILL_TASK);
      Busy(3000);	//The timer's next tick ends it, if it may be ended
    }
  }
  return r;
}
CBlkDev *dc_ide;
Bool DcIde(U8 *buf,I64 blk,I64 cnt,Bool wr)
{//The old IDE driver has no such function of its own. Its transfers, in pieces as it does them
  I64 n;
  while (cnt>0) {
    n=MinI64(cnt,MinI64(dc_ide->max_reads,dc_ide->max_writes));
    if (wr) ATAWriteBlks(dc_ide,buf,blk,n);
    else ATAReadBlks(dc_ide,buf,blk,n);
    buf+=n*BLK_SIZE;
    blk+=n;
    cnt-=n;
  }
  return TRUE;
}
U0 DcOut(U8 *fmt,...)
{
  U8 *b=StrPrintJoin(NULL,fmt,argc,argv),*p=b;
  while (*p) OutU8(0xE9,*p++);
  Free(b);
}
U8 *Dn(U8 *rest)
{
  return MStrPrint("%s/%s",dc_dir,rest);
}
U0 DcReady(I64 op)
{
  I64 i;
  DirMk(dc_dir);
  switch (op) {
    case 1:	//The folder's block is full: it has to grow
      for (i=0;i<14;i++) Put(Dn(MStrPrint("F%02d",i)),600,i);
      break;
    case 2:
      Put(Dn("A long name of a file.TXT"),5000,1);
      break;
    case 3:
      for (i=0;i<5;i++) Put(Dn(MStrPrint("Number %d of five.TXT",i)),3000,i);
      break;
    case 5: case 9:
      Put(Dn("One.TXT"),5000,1);
      break;
    case 7:
      Put(Dn("One.TXT"),5000,1);
      DirMk(Dn("Sub"));
      break;
    case 4: case 6: case 8:
      DirMk(Dn("Sub"));
      DirMk(Dn("Sub/Low"));
      Put(Dn("Sub/Low/In.TXT"),3000,2);
      Put(Dn("Sub/Two.TXT"),3000,3);
      DirMk(Dn("To"));
      break;
    case 10: case 11: case 16:
      Put(Dn("One.TXT"),5000,1);
      break;
    case 14:
      Put(Dn("Two.TXT"),5000,2);	//And as 13
    case 13:
      Put(Dn("One.TXT"),70000,1);
      break;
    case 15:
      DirMk(Dn("Sub"));
      DirMk(Dn("Sub/Low"));
      Put(Dn("Sub/Low/In.TXT"),3000,2);
      Put(Dn("Sub/Two.TXT"),3000,3);
      break;
  }
}
U0 DcOpen(U8 *name,U8 *flags,I64 room,I64 from,I64 cnt,I64 seed)
{//Written through an open file, four blocks at a time
  U8 *b=Pat((from+cnt)*BLK_SIZE,seed);
  CFile *f=FOpen(Dn(name),flags,room);
  if (f) {
    while (cnt>0) {
      FBlkWrite(f,b+from*BLK_SIZE,from,4);
      from+=4;
      cnt-=4;
    }
    FClose(f);
  }
}
U0 DcDo(I64)
{
  Silent;
  switch (dc_op) {
    case 0: case 1: DirMk(Dn("New"));		break;
    case 2: Del(Dn("A long name of a file.TXT"));	break;
    case 3: Del(Dn("*"));			break;
    case 4: DelTree(Dn("Sub"));			break;
    case 5: FileMove(Dn("One.TXT"),Dn("Another name.TXT"));	break;
    case 6: FileMove(Dn("Sub"),Dn("Another name"));	break;
    case 7: FileMove(Dn("One.TXT"),Dn("Sub/One.TXT"));	break;
    case 8: FileMove(Dn("Sub"),Dn("To/Sub"));	break;
    case 9: Touch(Dn("One.TXT"),"+H");		break;
    case 10: DcOpen("One.TXT","w",0,0,12,4);	break;
    case 11: DcOpen("One.TXT","w+",0,8,12,1);	break;
    case 12: DcOpen("Room.TXT","w",12,0,12,5);	break;
    case 13: case 14: Copy(Dn("One.TXT"),Dn("Two.TXT"));	break;
    case 15: CopyTree(Dn("Sub"),Dn("To"));	break;
    case 16: FileHide(Dn("One.TXT"));		break;
  }
  dc_done=TRUE;
}
U0 DcSweep(U8 let,U8 *name,I64 op)
{
  I64 k,ended=0,all=0;
  CTask *t;
  CBlkDev *bd=Let2BlkDev(let);
  for (k=1;k<150;k++) {
    StrPrint(dc_dir,"%C:/%s%03d",let,name,k);
    DcOut("AT %s %d\n",name,k);
    DcReady(op);
    dc_op=op;
    dc_done=FALSE;
    dc_n=0;
    dc_cut=k;
    t=Spawn(&DcDo,NULL,"Cutter");
    while (TaskValidate(t)) Sleep(1);
    DcOut("WAS %d %d\n",dc_n,dc_done);
    dc_cut=0;
    all++;
    if (!dc_done) ended++;	//In the middle, or right after the whole operation
    if (dc_n<k) break;	//It was through before its turn came
  }
  DrvsFlushAll;
  DcOut("SNAP %s %d %d\n",name,all,ended);
  Sleep(4000);
}
U0 DcAll()
{
  U8 l,d=0,*names="mkdir\0mkgrow\0del\0delmany\0deltree\0rename\0rendir\0move\0movedir\0touch\0opennew\0openmore\0openroom\0copy\0copyover\0copytree\0hide\0";
  I64 i,only=@ONLY@;
  CBlkDev *bd;
  DcOut("BEGIN\n");
  while (!desktop_drawn) Sleep(100);
  Sleep(2000);
  Silent;
  if (@IDE@) MountIDEAuto;
  for (i=0;i<20 && !d;i++) {//A USB disk comes later
    for (l='D';l<='Z' && !d;l++)
      if (Let2Drv(l,FALSE)) {
	if (FileFind(N(l,"@MARK@.TXT"))) d=l;
      }
    if (!d) Sleep(1000);
  }
  if (!d) {
    DcOut("NODISK\n");
    return;
  }
  if (@RED@) Fmt(d,TRUE,FALSE,FSt_REDSEA);
  bd=Let2BlkDev(d);
  dc_real=bd->RAM_dsk;
  if (@IDE@) {
    dc_ide=bd;
    dc_real=&DcIde;
    bd->type=6;	//BDT_NVME, only for the way the kernel calls it
  }
  bd->RAM_dsk=&DcXfer;
  for (i=0;i<17;i++)
    if (Bt(&only,i)) DcSweep(d,LstSub(i,names),i);
  if (!@IDE@) bd->RAM_dsk=dc_real;
  DcOut("END\n");
}
DcAll;
'''

# The same with the real causes: the disk is slow (ten writes a second), and the task that works on it is ended by Ctrl-Alt-X, by the
# end of the program that started it, and by a shutdown that doesn't wait for it
CAUSES = GUEST.rsplit("U0 DcAll()", 1)[0] + r'''
Bool dc_copy=FALSE;
I64 dc_did=0;	//Operations that worked, in this round
U0 DcWork()
{//Makes folders, moves one of them and deletes them, again and again. RedSea moves nothing to another folder
  Silent;
  while (TRUE) {
    if (dc_copy) {//Every second round begins with a copy of a few pieces
      if (Copy(N(*dc_dir,"One.TXT"),Dn("Two.TXT"))) dc_did++;
      Del(Dn("Two.TXT"));
      dc_did++;
    }
    if (DirMk(Dn("New"))) dc_did++;
    if (DirMk(Dn("New/Low"))) dc_did++;
    if (!@RED@ && FileMove(Dn("New/Low"),Dn("Moved"))) dc_did++;
    if (FileMove(Dn("New"),Dn("Another name"))) dc_did++;
    if (!@RED@ && DelTree(Dn("Moved"))) dc_did++;
    if (DelTree(Dn("Another name"))) dc_did++;
  }
}
U0 DcChild(I64)
{
  DcWork;
}
U0 DcCauses()
{
  U8 l,d=0;
  I64 i;
  CTask *t;
  while (!desktop_drawn) Sleep(100);
  Sleep(2000);
  Silent;
  for (i=0;i<20 && !d;i++) {//A USB disk comes later
    for (l='D';l<='Z' && !d;l++)
      if (Let2Drv(l,FALSE)) {
	if (FileFind(N(l,"@MARK@.TXT"))) d=l;
      }
    if (!d) Sleep(1000);
  }
  if (!d) {
    DcOut("NODISK\n");
    return;
  }
  if (@RED@) Fmt(d,TRUE,FALSE,FSt_REDSEA);
  Put(N(d,"One.TXT"),150000,1);
  DcOut("SLOW\n");
  Sleep(1000);
  for (i=0;i<13;i++) {
    StrPrint(dc_dir,"%C:/Round%02d",d,i);
    DirMk(dc_dir);
    dc_did=0;
    dc_copy=i&1;
    if (i<6) {
      t=User("Call(0x%X);\n",&DcWork);
      Sleep(2000+i*130);
      DcOut("KEY\n");
    } else if (i<12)
      t=User("Spawn(0x%X,NULL,\"Child\",,Fs);Sleep(%d);Exit;\n",&DcChild,2000+i*130);
    else {//The names here aren't known in a new terminal: addresses are
      t=User("Call(0x%X);\n",&DcWork);
      User("Ed(\"C:/Home/Unsaved.TXT\");\n");
      Sleep(2000);
      DcOut("SHUT\n");
    }
    while (TaskValidate(t)) Sleep(1);
    DcOut("GONE %d\n",i);
    DrvsFlushAll;
    DcOut("SNAP %d %d\n",i,dc_did);
    Sleep(3000);
  }
}
DcCauses;
'''


# Two names for the same clusters, as build 12 and older could leave them
TWO = st.COMMON + r'''
U0 Main()
{
  U8 d=0,l;
  I64 i;
  for (i=0;i<20 && !d;i++) {
    for (l='D';l<='Z' && !d;l++)
      if (Let2Drv(l,FALSE)) {
	if (FileFind(N(l,"FATMARK.TXT"))) d=l;
      }
    if (!d) Sleep(1000);
  }
  if (!d) return;
  Say("DiskCheck finds them",DiskCheck(d)>0);
  Say("DskChk finds them",DskChk(d)>0);
  Say("DskTwoNames counts them all: @N@",DskTwoNames(d)==@N@);
  if (@FIX@) {
    DskChk(d,TRUE,FALSE);
    if (@PART@) {
      DskChk(d,TRUE,FALSE);
      Say("the pair that can't be separated is still counted, and only that one",DskTwoNames(d)==1);
    } else {
      DskChk(d,TRUE,FALSE);
      Say("after DskChk(,TRUE) DiskCheck finds nothing",!DiskCheck(d));
      Say("and DskChk neither",!DskChk(d));
    }
  } else {
    Del(N(d,"ONE.TXT"));
    Put(N(d,"NEW.TXT"),5000,7);
    try
      i=Is(N(d,"TWO.TXT"),5000,1);
    catch {
      Fs->catch_except=TRUE;
      i=-1;
    }
    CatPrint(so,"One name deleted, a file written. Is the other name's file still right? %d (1 yes, 0 no, -1 can't be read)\n",i);
    CatPrint(so,"DskChk after that: %d\n",DskChk(d,TRUE,FALSE));
  }
}
try
  Main;
catch {
  CatPrint(so,"FAIL exception %c\n",Fs->except_ch);
  Fs->catch_except=TRUE;
}
U8 *shown=DocSave(DocPut);
FileWrite("C:/Home/Shown.TXT",shown,StrLen(shown));
CatPrint(so,"END\n");
FileWrite("C:/Home/StOut.TXT",so,StrLen(so));
;
'''


class Found:
    def __init__(self):
        self.owner, self.shared, self.freed, self.dots, self.size, self.files = {}, [], [], [], [], {}
        self.lost = 0

    def own(self, block, name):
        if block in self.owner:
            self.shared.append((self.owner[block], name))
            return False
        self.owner[block] = name
        return True


def fat(data):
    """What is wrong on a FAT32 volume"""
    f = Found()
    reserved, = struct.unpack_from("<H", data, 14)
    spc, copies = data[13], data[16]
    sects, per_fat = struct.unpack_from("<II", data, 32)
    root, = struct.unpack_from("<I", data, 44)
    first = reserved + copies*per_fat
    count = (sects - first)//spc
    table = [x & 0xFFFFFFF for x in struct.unpack_from(f"<{count + 2}I", data, reserved*512)]

    def chain(c, name):
        out = []
        while 2 <= c < count + 2:
            if not table[c]:
                f.freed.append(name)
                break
            if not f.own(c, name):
                break
            out.append(c)
            c = table[c]
        return out

    def walk(c, path, parent):
        body = b"".join(data[(first + (x - 2)*spc)*512:(first + (x - 1)*spc)*512] for x in chain(c, path or "/"))
        long, subs = [], []
        entries = [body[i:i + 32] for i in range(0, len(body), 32)]
        if path and (len(entries) < 2 or entries[1][:11] != b"..         "):
            f.dots.append(path + " has no '..'")
        for e in entries:
            if not e or not e[0]:
                break
            if e[0] == 0xE5:
                long = []
                continue
            if e[11] & 0x3F == 15:
                long.insert(0, (e[1:11] + e[14:26] + e[28:32]).decode("utf-16-le").split("\0")[0])
                continue
            clus = struct.unpack_from("<H", e, 26)[0] | struct.unpack_from("<H", e, 20)[0] << 16
            size, = struct.unpack_from("<I", e, 28)
            name = "".join(long) or ".".join(x for x in (e[:8].decode("latin-1").strip(), e[8:11].decode("latin-1").strip()) if x)
            long = []
            if e[:11] == b"..         ":
                if clus != (0 if parent == root else parent):
                    f.dots.append(f"{path}/.. leads to cluster {clus}, not {parent}")
            elif e[0] != 0x2E and not e[11] & 8:
                subs.append((clus, f"{path}/{name}", e[11] & 16, size))
        for clus, name, folder, size in subs:
            if folder:
                if clus in f.owner:
                    f.shared.append((f.owner[clus], name))
                else:
                    walk(clus, name, c)
            else:
                own = chain(clus, name) if clus else []
                f.files[name] = b"".join(data[(first + (x - 2)*spc)*512:(first + (x - 1)*spc)*512] for x in own)[:size]
                if len(own)*spc*512 < size and name not in f.freed and not any(name in x for x in f.shared):
                    f.size.append(name)
    walk(root, "", root)
    f.lost = sum(1 for c in range(2, count + 2) if table[c] and c not in f.owner)
    return f


def red(data, at):
    """What is wrong on a RedSea volume. Its block numbers count from the disk's start."""
    f = Found()
    _, _, root, bits = struct.unpack_from("<4Q", data, 8)
    base = at + bits        # Of the bitmap's first bit: the bitmap's own last block
    bitmap = data[512:(1 + bits)*512]
    used = {base + i for i in range(1, len(data)//512 - bits) if bitmap[i >> 3] >> (i & 7) & 1}

    def extent(c, size, name):
        for b in range(c, c + (size + 511)//512):
            if b not in used:
                f.freed.append(name)
                return
            if not f.own(b, name):
                return

    def walk(c, size, path):
        # Where '..' leads isn't checked: a folder that grows gets a new place, its folders keep the old one, and nobody reads it
        extent(c, size, path or "/")
        body = data[(c - at)*512:(c - at)*512 + size]
        entries = [struct.unpack_from("<H38sQQQ", body, i) for i in range(0, len(body) - 63, 64)]
        if len(entries) < 2 or entries[1][1].split(b"\0")[0] != b"..":
            f.dots.append((path or "/") + " has no '..'")
        for attr, name, clus, size, _ in entries[2:]:
            if not name[0]:
                break
            if attr & 0x100:
                continue
            name = path + "/" + name.split(b"\0")[0].decode("latin-1")
            if attr & 16:
                if clus in f.owner:
                    f.shared.append((f.owner[clus], name))
                else:
                    walk(clus, size, name)
            else:
                extent(clus, size, name)
                f.files[name] = data[(clus - at)*512:(clus - at)*512 + size]
    walk(root, struct.unpack_from("<Q", data, (root - at)*512 + 48)[0], "")
    f.lost = len(used - set(f.owner))
    return f


@functools.cache
def pat(size, seed):
    return bytes(65 + (i//7 + i//512*3 + seed) % 26 for i in range(size))


NAMES = "mkdir mkgrow del delmany deltree rename rendir move movedir touch opennew openmore openroom copy copyover copytree hide".split()
OPEN = ("opennew", "openmore", "openroom")
# What a file may hold afterwards, where it isn't simply absent: size and seed (see Pat in storage_vm.py)
MAY = {"opennew": {"One.TXT": [(5000, 1), (6144, 4)]}, "openmore": {"One.TXT": [(5000, 1), (10240, 1)]}, "openroom": {"Room.TXT": [(6144, 5)]},
       "copy": {"One.TXT": [(70000, 1)], "Two.TXT": [(70000, 1)]}, "copyover": {"One.TXT": [(70000, 1)], "Two.TXT": [(5000, 2), (70000, 1)]},
       "copytree": {"In.TXT": [(3000, 2)], "Two.TXT": [(3000, 3)]}, "hide": {"One.TXT": [(5000, 1)]}, "rename": {"*": [(5000, 1)]},
       "move": {"*": [(5000, 1)]}}
STAY = {"copy": "One.TXT", "copyover": "Two.TXT", "openmore": "One.TXT", "hide": "One.TXT"}       # These may not be gone either


def contents(files, name, times):
    """Files that are neither as before nor as they should become"""
    if not name:        # The worker of the real causes
        return [k for k, v in files.items() if k.endswith("/Two.TXT") and v != pat(150000, 1)], []
    bad, mine = [], {k: v for k, v in files.items() if k.startswith("/" + name + "0") or k.startswith("/" + name + "1")}
    for path, body in mine.items():
        may = MAY.get(name, {})
        may = may.get(path.rsplit("/", 1)[1], may.get("*"))
        if may and body not in [pat(*x) for x in may]:
            bad.append(path)
    gone = [f"/{name}{k:03d}/{STAY[name]}" for k in range(1, times + 1)] if name in STAY else []
    return bad, [x for x in gone if x not in mine]


def judge(data, kind, at, lost, old, name="", times=0):
    """What is wrong now and wasn't before, and how many clusters nobody owns"""
    got = red(data, at) if kind == "red" else fat(data)
    what = []
    if got.lost > lost:
        what.append(f"{got.lost - lost} blocks or clusters that nobody owns")
    for word, items in (("same clusters twice: ", got.shared), ("leads to free clusters: ", got.freed), ("'..': ", got.dots),
                        ("longer than its clusters: ", got.size)):
        new = [str(x) for x in items if str(x) not in old]
        old.update(new)
        if new:
            what.append(f"{word}{len(new)} times, {new[0]}")
    half, gone = contents(got.files, name, times)
    if half:
        what.append(f"neither the old file nor the new one: {len(half)} times, {half[0]}")
    if gone:
        what.append(f"gone: {len(gone)} times, {gone[0]}")
    return what, got.lost


BUS = {"sata": ["-device", "ide-hd,drive=e,bus=ide.1"], "nvme": ["-device", "nvme,serial=x,drive=e"],
       "usb": ["-device", "qemu-xhci", "-device", "usb-storage,drive=e"], "ide": ["-device", "ide-hd,drive=e,bus=ide.0,unit=0"]}


def start(image, folder, code, kind, bus="sata", only=0):
    extra, port = folder / "extra.raw", folder / "port.txt"
    st.test_disk(extra, True)
    boot = ["-drive", "", "-device", "ide-hd,drive=d,bus=ide.0"]
    if bus == "ide":
        boot = ["-drive", "", "-device", "ahci,id=ah", "-device", "ide-hd,drive=d,bus=ah.0,bootindex=1",
                "-drive", f"id=cd,if=none,format=raw,media=cdrom,file={folder}/cd.raw", "-device", "ide-cd,drive=cd,bus=ide.1"]
        (folder / "cd.raw").write_bytes(bytes(1 << 20))
    raw, c = st.boot_disk(image, folder, code.replace("@RED@", str(int(kind == "red"))).replace("@MARK@", "REDMARK" if kind == "red" else "FATMARK")
                          .replace("@ONLY@", str(only)).replace("@IDE@", str(int(bus == "ide"))))
    boot[1] = f"id=d,if=none,format=raw,cache=unsafe,file={raw}"
    log = (folder / "qemu.txt").open("wb")
    p = subprocess.Popen(
        ["qemu-system-x86_64", "-name", f"dircut-{kind}", "-machine", "pc" if bus == "ide" else "q35", "-accel", "kvm", "-smp", "2", "-m", "2048", "-nic", "none",
         "-display", "none", "-monitor", "stdio", "-debugcon", f"file:{port}", "-global", "isa-debugcon.iobase=0xe9",
         "-drive", f"if=pflash,format=raw,readonly=on,file={sv.FW}/OVMF_CODE.4m.fd",
         "-drive", f"if=pflash,format=raw,cache=unsafe,file={folder}/vars.fd", *boot,
         "-drive", f"id=e,if=none,format=raw,cache=unsafe,file={extra}", *BUS[bus]],
        stdin=subprocess.PIPE, stdout=log, stderr=log, text=True)
    return p, log, raw, c, extra, port


def errors(c):
    for name in sv.run("mdir", "-b", "-i", c, "::/Logs", ok=False).decode("latin-1").split():
        for line in sv.run("mtype", "-i", c, name, ok=False).decode("latin-1").splitlines():
            if "ompile error" in line or "Except:" in line:
                print("      log:", line[:220])


def causes(image, kind, say):
    folder = ROOT / "build/dir-cut" / ("causes-" + kind)
    shutil.rmtree(folder, ignore_errors=True)
    folder.mkdir(parents=True)
    p, log, raw, c, extra, port = start(image, folder, CAUSES, kind)
    at, mb = (st.RED_AT, st.RED_MB) if kind == "red" else (st.FAT_AT, st.FAT_MB)
    began = last = time.time()
    done, lost, old, rounds, asked, text = 0, 0, set(), 0, 0, ""

    def mon(*lines):
        for line in lines:
            try:
                p.stdin.write(line + "\n")
                p.stdin.flush()
            except BrokenPipeError:     # It has switched off
                return
            time.sleep(.5 if line.startswith("sendkey") else .1)

    def look():
        with extra.open("rb") as f:
            f.seek(at*512)
            return judge(f.read(mb*2048*512), kind, at, lost, old)
    try:
        while time.time() < began + 500 and p.poll() is None:
            mon("info status")
            text = port.read_text("latin-1") if port.exists() else ""
            new = text.split("\n")[:-1][done:]
            if not new and asked and time.time() > asked + 12:
                mon(f"screendump {folder}/box.ppm", "sendkey tab", "sendkey ret")       # "Shut down anyway"
                asked = 0
            if not new and time.time() > last + 90:
                break
            for line in new:
                done, last = done + 1, time.time()
                word = line.split()
                if word[0] == "NODISK":
                    return say(False, f"{kind} causes: the test's disk wasn't found")
                if word[0] == "SLOW":
                    mon("block_set_io_throttle e 0 0 0 0 0 10")
                elif word[0] == "KEY":
                    mon("sendkey ctrl-alt-x")
                elif word[0] == "SHUT":
                    mon(*(f"sendkey {k}" for k in ("u", "n", "s")), f"screendump {folder}/typed.ppm",
                        *(f"sendkey {k}" for k in ("meta_l", "up", "up", "ret", "ret")))
                    asked = time.time()
                elif word[0] == "SNAP":
                    rounds += 1
                    time.sleep(.5)
                    what, lost = look()
                    did = int(word[2])
                    say((did or int(word[1]) & 1) and not what, f"{kind} {'Ctrl-Alt-X' if int(word[1]) < 6 else 'end of the program'}, round {word[1]}: {did} operations before the end" + "".join("; " + x for x in what))
        off = p.poll() is not None
        if not rounds:
            return say(False, f"{kind} causes: nothing was tried")
        what, lost = look()
        say(off and not what, f"{kind} 'Shut down anyway'" + ("" if off else ": it didn't switch off") + "".join("; " + x for x in what))
        if not off:
            mon(f"screendump {folder}/end.ppm")
            time.sleep(1)
    finally:
        p.kill()
        p.wait()
        try:
            p.stdin.close()
        except BrokenPipeError:
            pass
        log.close()
        errors(c)
        raw.unlink()
    say(rounds == 12 and (folder / "box.ppm").exists(), f"{kind}: {rounds} of 12 rounds, and the shutdown asked about the unsaved text")


def two(image, what, say):
    """Three names for one file, two names for a folder in one place, a folder whose move wasn't finished, a folder that
    has a second name inside itself. "part": and a folder whose '..' leads to neither place, so that DskChk can't part it. Not tried here: a rename that
    fails at the end (the file is then called TwoNames-NAME, and a message says so)"""
    folder = ROOT / "build/dir-cut" / f"two-{what}"
    shutil.rmtree(folder, ignore_errors=True)
    folder.mkdir(parents=True)
    extra = folder / "extra.raw"
    st.test_disk(extra, False)
    v = f"{extra}@@{st.FAT_AT*512}"
    for name in ("ONE.TXT", "THREE.TXT", "TWO.TXT"):
        sv.run("mcopy", "-i", v, "-", "::/" + name, data=pat(5000, 1))
    pairs = [("ONE.TXT", "TWO.TXT"), ("ONE.TXT", "THREE.TXT"), ("OLD", "OLD2"), ("MOVED", "MOVED2"), ("LOOP", "SELF")]
    sv.run("mmd", "-i", v, "::/OLD", "::/OLD2", "::/TO", "::/MOVED", "::/TO/MOVED2", "::/LOOP", "::/LOOP/SELF")
    for name, seed in (("OLD/IN.TXT", 2), ("MOVED/IN.TXT", 3), ("LOOP/IN.TXT", 4)):
        sv.run("mcopy", "-i", v, "-", "::/" + name, data=pat(3000, seed))
    if what == "part":
        sv.run("mmd", "-i", v, "::/BAD", "::/TO/BAD2")
        pairs.append(("BAD", "BAD2"))
    raw = bytearray(extra.read_bytes())
    entry = {n: raw.index("".join(x.ljust(k) for x, k in zip((n + ".").split("."), (8, 3))).encode(), st.FAT_AT*512)
             for n in {x for pair in pairs for x in pair}}
    for a, b in pairs:
        raw[entry[b] + 20:entry[b] + 22] = raw[entry[a] + 20:entry[a] + 22]
        raw[entry[b] + 26:entry[b] + 28] = raw[entry[a] + 26:entry[a] + 28]
    if what == "part":
        at = st.FAT_AT*512
        first = struct.unpack_from("<H", raw, at + 14)[0] + 2*struct.unpack_from("<I", raw, at + 36)[0]
        clus = lambda n: struct.unpack_from("<H", raw, entry[n] + 26)[0]        # noqa: E731
        struct.pack_into("<H", raw, at + (first + clus("BAD") - 2)*512 + 32 + 26, clus("OLD"))
    extra.write_bytes(raw)
    disk, c = st.boot_disk(image, folder, TWO.replace("@FIX@", str(int(what != "show"))).replace("@PART@", str(int(what == "part")))
                           .replace("@N@", str(len(pairs))))
    shown = ""

    def answer():
        nonlocal shown
        shown = sv.run("mtype", "-i", c, "::/Home/Shown.TXT", ok=False).decode("latin-1")
        return sv.run("mtype", "-i", c, "::/Home/StOut.TXT", ok=False).decode("latin-1")
    text, _ = st.vm(folder, st.sata(disk) + st.sata(extra, "e", 1), 120, answer)
    st.said(text, say, "two names")
    (folder / "shown.txt").write_text(shown)
    with extra.open("rb") as f:
        f.seek(st.FAT_AT*512)
        got = fat(f.read(st.FAT_MB*2048*512))
    print(f"      then: {sorted(got.files)}, shared {got.shared}, freed {got.freed}, lost {got.lost}, '..' {got.dots}")
    files = {"/ONE.TXT": (5000, 1), "/TWO.TXT": (5000, 1), "/THREE.TXT": (5000, 1), "/OLD/IN.TXT": (3000, 2), "/MOVED/IN.TXT": (3000, 3),
             "/LOOP/IN.TXT": (3000, 4)}
    if what == "part":
        say(len(got.shared) == 1 and "BAD" in got.shared[0][0] and not got.freed and not got.lost, "two names: only the pair BAD is left, read from here")
        say(bool(re.search(r"can't be separated[^\n]*BAD", shown)), "two names: the message names the pair that stays")
    if what == "fix":
        say(not got.shared and not got.freed and not got.lost and not got.dots, "two names: the disk is whole, read from here")
    if what != "show":
        say({k: x for k, x in got.files.items() if "FATMARK" not in k} == {k: pat(*x) for k, x in files.items()}, "two names: each file is there once, with its contents")
    disk.unlink()


def one(image, kind, say, bus="sata", ops=NAMES):
    ops = [x for x in ops if kind != "red" or x not in ("move", "movedir", "hide")]
    print(f"-- {bus}, {'RedSea' if kind == 'red' else 'FAT32'}", flush=True)
    folder = ROOT / "build/dir-cut" / f"{bus}-{kind}"
    shutil.rmtree(folder, ignore_errors=True)
    folder.mkdir(parents=True)
    p, log, raw, c, extra, port = start(image, folder, GUEST, kind, bus, sum(1 << NAMES.index(x) for x in ops))
    at, mb = (st.RED_AT, st.RED_MB) if kind == "red" else (st.FAT_AT, st.FAT_MB)
    began = last = time.time()
    seen, lost, old, text, names = 0, 0, set(), "", []
    try:
        while time.time() < began + 600 and p.poll() is None and "END\n" not in text and "NODISK" not in text:
            time.sleep(.1)
            p.stdin.write("info status\n")      # Asking often keeps QEMU going: see slot_vm.start
            p.stdin.flush()
            text = port.read_text("latin-1") if port.exists() else ""
            snaps = [x.split() for x in text.split("\n")[:-1] if x.startswith("SNAP ")]
            if len(snaps) <= seen:
                if time.time() > last + 90:
                    break       # Nothing for so long: see end.ppm
                continue
            last = time.time()
            _, name, times, ended = snaps[seen]
            seen += 1
            p.stdin.write("stop\n")         # The next operation waits until this one's traces are copied
            p.stdin.flush()
            time.sleep(.5)
            with extra.open("rb") as f:
                f.seek(at*512)
                data = f.read(mb*2048*512)
            p.stdin.write("cont\n")
            p.stdin.flush()
            what, lost = judge(data, kind, at, lost, old, name, int(times))
            names.append(name)
            if name in OPEN:    # These can't be whole: see docs/SHUTDOWN.md. Lost room and, with a size given to FOpen, a half file
                bad = [x for x in what if "nobody owns" not in x and not (name == "openroom" and "neither" in x)]
                print("      " + name + ", as documented: " + "; ".join(x for x in what if x not in bad))
                what = bad
            say(not what and int(ended) > 0, f"{kind} {name}: {times} tries, the task was ended in {ended} of them" + "".join("; " + x for x in what))
        p.stdin.write(f"screendump {folder}/end.ppm\n")
        p.stdin.flush()
        time.sleep(1)
    except BrokenPipeError:
        pass
    finally:
        p.kill()
        p.wait()
        try:
            p.stdin.close()
        except BrokenPipeError:
            pass
        log.close()
    want = len(ops)
    say(len(names) == want and "END\n" in text, f"{kind}: all operations were tried ({len(names)} of {want}) in {time.time() - began:.0f} s")
    if len(names) != want:
        print("      the last it said:", text.split("\n")[-4:])
        errors(c)
    raw.unlink()


def main():
    image = Path(sys.argv[1]).resolve()
    failed = 0

    def say(ok, what):
        nonlocal failed
        failed += not ok
        print("ok  " if ok else "FAIL", what, flush=True)
    for kind in sys.argv[2:] or ["fat", "red", "causes-fat", "causes-red", "usb", "nvme", "ide", "two-fix", "two-part"]:
        if kind in BUS:
            one(image, "fat", say, kind, ["mkdir", "rename", "move", "copy"])       # The code above the driver is the same for all
        elif kind.startswith("two-"):
            two(image, kind.removeprefix("two-"), say)
        elif kind.startswith("causes-"):
            causes(image, kind.removeprefix("causes-"), say)
        else:
            one(image, kind, say)
    print(f"{failed} failed" if failed else "all passed")
    return bool(failed)


if __name__ == "__main__":
    sys.exit(main())
