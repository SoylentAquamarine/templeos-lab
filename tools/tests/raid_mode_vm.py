#!/usr/bin/env python3
"""An Intel disk controller in RAID mode (class 0104), and a disk that belongs to a RAID array.

QEMU has no such controller. So this runs on an image whose kernel was built to take QEMU's AHCI controller for
one: in AhciIs (Kernel/BlkDev/DskAhci.HC) set cls to 0x010400 for the id 0x29228086, in AhciHba set raid to TRUE.
    python3 -B tools/tests/raid_mode_vm.py PRETENDIMAGE [nolink]
nolink: the kernel was also built with
    if ((r(I64)&0xFFF)>=0x180 && !(r[11]&0xF00)) return 0;
as the first line of AhciLink: like a controller whose firmware woke only the disk that it started from. On the HP 17
laptop CalicOS saw no link at the second disk (2 January 2027). The kernel must wake it.
"""
import hashlib
import sys
import tempfile
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[2]))
from tools.tests import slot_vm as sv, storage_vm as st  # noqa: E402

PROGRAM = r'''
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


def main():
    image, bad = Path(sys.argv[1]).resolve(), 0
    for member in (False, True):
        lines, same = run(image, member)
        marks = [x for x in lines if x.startswith("mark")]
        ok = "END" in lines and (not marks and "disks 1" in lines and same if member else
                                 len(marks) == 1 and "disks 2" in lines)
        bad += not ok
        print("ok  " if ok else "FAIL", "a disk of an array is left alone" if member else "a plain disk is mounted", lines,
              "" if not member else "unchanged" if same else "CHANGED", flush=True)
    return int(bool(bad))


if __name__ == "__main__":
    sys.exit(main())
