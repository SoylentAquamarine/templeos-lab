#!/usr/bin/env python3
"""An Intel disk controller in RAID mode (class 0104), and a disk that belongs to a RAID array.

QEMU has no such controller. So this runs on an image whose kernel was built to take QEMU's AHCI controller for
one: in AhciIs (Kernel/BlkDev/DskAhci.HC) set cls to 0x010400 for the id 0x29228086, in AhciHba set raid to TRUE.
    python3 -B tools/tests/raid_mode_vm.py PRETENDIMAGE [nolink|first]
nolink: the kernel was also built with
    if ((r(I64)&0xFFF)>=0x180 && !(r[11]&0xF00)) return 0;
as the first line of AhciLink, and in AhciHba, before "ports=0;", with
    if (!late) for (i=1;i<6;i++) *(abar+0x12C+i*0x80)(U32 *)=0;
That is a controller whose firmware woke only the disk that it started from. On the HP 17
laptop CalicOS saw no link at the second disk (2 January 2027). The kernel must wake it.
first: the other way round, ports 0 to 4 asleep and the system on port 5, with four more disks before it:
    if ((r(I64)&0xFFF)<0x380 && !(r[11]&0xF00)) return 0;      and for (i=0;i<5;i++)
The disk it was started from must come first and may not be crowded out. No pretended RAID is needed for this one.
"""
import hashlib
import re
import sys
import tempfile
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[2]))
from tools.tests import slot_vm as sv, storage_vm as st  # noqa: E402

PROGRAM = r'''
U8 rm_line[100];
U0 RmMain()	//A kernel variable without a declaration is its address
{
  U8 *s=MStrPrint("disks %d\n",*ahci_cnt(I64 *)),*t,*name;
  I64 i;
  for (i='D';i<='Z';i++) {
    name=MStrPrint("%c:/FATMARK.TXT",i);
    if (blkdev.drvs[i-'A'].dv_signature==DRV_SIGNATURE_VAL && FileFind(name)) {
      t=MStrPrint("%smark %c\n",s,i); Free(s); s=t;
    }
    Free(name);
  }
  if (name=StrFind("AHCI ports ",*(boot_screen(I64 *)+2))) {	//What the start-up said about sleeping ports
    for (i=0;name[i] && name[i]!='\n' && i<99;i++) rm_line[i]=name[i];
    rm_line[i]=0;
    t=MStrPrint("%s%s\n",s,rm_line); Free(s); s=t;
  }
  t=MStrPrint("%sEND\n",s); Free(s);
  FileWrite("::/Home/StOut.TXT",t,StrLen(t));
  Free(t);
}
RmMain;
'''


def run(image, member):
    with tempfile.TemporaryDirectory(dir=Path(__file__).resolve().parents[2] / "build") as d:
        folder = Path(d)
        raw, c = st.boot_disk(image, folder, PROGRAM)
        extra = folder / "extra.raw"
        st.test_disk(extra, False)
        if member:
            with extra.open("r+b") as f:
                f.seek(-1024, 2)
                f.write(b"Intel Raid ISM Cfg Sig. 1.0.00")
        before = hashlib.sha256(extra.read_bytes()).digest()
        text, _ = st.vm(folder, st.sata(raw) + st.sata(extra, "e", 1), 150,
                        lambda: sv.run("mtype", "-i", c, "::/Home/StOut.TXT", ok=False).decode("latin-1"))
        same = hashlib.sha256(extra.read_bytes()).digest() == before
    return text.split("\n"), same


def first(image):
    """The system's disk is on the last port, and the four before it only wake up when asked."""
    with tempfile.TemporaryDirectory(dir=Path(__file__).resolve().parents[2] / "build") as d:
        folder = Path(d)
        raw, c = st.boot_disk(image, folder, PROGRAM)
        more = []
        for i in range(4):
            st.test_disk(folder / f"extra{i}.raw", False)
            more += st.sata(folder / f"extra{i}.raw", f"e{i}", i)
        text, _ = st.vm(folder, more + st.sata(raw, "d", 5), 150,
                        lambda: sv.run("mtype", "-i", c, "::/Home/StOut.TXT", ok=False).decode("latin-1"))
    lines = text.split("\n")
    ok = "END" in lines and "disks 4" in lines and sum(x.startswith("mark") for x in lines) == 3
    print("ok  " if ok else "FAIL", "the disk it was started from is C, and three of the four others are there", lines)
    return int(not ok)


def main():
    image, bad = Path(sys.argv[1]).resolve(), 0
    if "first" in sys.argv[2:]:
        return first(image)
    nolink = "nolink" in sys.argv[2:]
    for member in (False, True):
        lines, same = run(image, member)
        marks = [x for x in lines if x.startswith("mark")]
        ok = "END" in lines and (not marks and "disks 1" in lines and same if member else
                                 len(marks) == 1 and "disks 2" in lines)
        woke = [x for x in lines if x.startswith("AHCI ports")]
        if nolink:
            m = re.search(r"without a link ([0-9A-F]+), with one after a reset ([0-9A-F]+)", " ".join(woke))
            ok = ok and m and int(m[1], 16) & 2 and m[2] == "2"
        bad += not ok
        print("ok  " if ok else "FAIL", "a disk of an array is left alone" if member else "a plain disk is mounted", lines,
              "" if not member else "unchanged" if same else "CHANGED", flush=True)
    return int(bool(bad))


if __name__ == "__main__":
    sys.exit(main())
