#!/usr/bin/env python3
"""The computer's clock in UTC and in local time: python3 -B tools/tests/rtc_utc_vm.py IMAGE

QEMU's clock chip starts at a given time. "clock_utc=1" in C:/etc/Settings.TXT says that it holds UTC, as Linux keeps it.
  local   without the setting: what the chip says is shown, as always
  winter, summer  with it: five and four hours less. The log's first line of the start has that time too
  sums    from UTC to local time and back, around every change of 2026 to 2040, compared with Python's US/Eastern
  set     the clock set to a local time: the chip gets UTC. The setting changed: the chip changes, the time shown stays
  net     a time server's answer (made up here, nothing is sent), in the hour of November that comes twice
Pictures of the window "Date and time": build/rtc/CASE.ppm
"""
import datetime as dt
import re
import shutil
import sys
import tempfile
from pathlib import Path
from zoneinfo import ZoneInfo

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT))
from tools.tests import slot_vm as sv, storage_vm as st  # noqa: E402

NY, UTC = ZoneInfo("America/New_York"), dt.timezone.utc

PROGRAM = r'''
U8 *rt_out;
U0 RtSay(U8 *fmt,...)
{
  U8 *a=StrPrintJoin(NULL,fmt,argc,argv),*b=MStrPrint("%s%s\n",rt_out,a);
  Free(a);
  Free(rt_out);
  rt_out=b;
}
I64 RtChip(I64 num)
{
  I64 n;
  PUSHFD
  CLI
  OutU8(0x70,num);
  n=InU8(0x71);
  POPFD
  return n;
}
U0 RtShow(U8 *what)
{//What is shown, and what is in the chip (BCD)
  CDateStruct ds;
  Date2Struct(&ds,Now+local_time_offset);
  RtSay("%s shown %04d-%02d-%02d %02d:%02d chip %02X-%02X-%02X %02X:%02X",what,ds.year,ds.mon,ds.day_of_mon,ds.hour,ds.min,
	RtChip(9),RtChip(8),RtChip(7),RtChip(4),RtChip(2));
}
Bool RtAsk(I64,I64 *_unix)
{//Instead of NtpAsk
  *_unix=NETUTC;
  return TRUE;
}
U0 RtEnd(I64)
{//When the window is there, for the picture
  Sleep(4000);
  FileWrite("::/Home/StOut.TXT",rt_out,StrLen(rt_out));
}
U0 RtMain()
{
  CDateStruct ds;
  CDate day;
  I64 i,j,t,keep_ip;
  Bool keep_up;
  U8 *f;
  rt_out=StrNew("");
  for (i=0;i<90 && !FileFind("::/Logs/System.log");i++) Sleep(1000);	//Its first line must come before the clock is changed
  Sleep(7000);
  RtShow("start");
  if (f=FileRead("::/Logs/System.log",&i)) {	//Here, not from the disk afterwards: QEMU may end in the middle of a later write
    if (i>2000) f[2000]=0;
    RtSay("LOG\n%s",f);
    Free(f);
  }
  if (clock_utc) {
    MemSet(&ds,0,sizeof(CDateStruct));
    for (i=2026;i<=2040;i++)
      for (j=0;j<2;j++) {
	ds.year=i;
	ds.mon=3+8*j;
	ds.day_of_mon=1;
	day=Struct2Date(&ds);
	for (t=day.date*1440;t<(day.date+16)*1440;t+=30)
	  RtSay("S %d %d %d %d %d",i,ds.mon,t-day.date*1440,ClockLocal(t)-day.date*1440,ClockUTC(ClockLocal(t))-day.date*1440);
      }
    ds.year=2027; ds.mon=12; ds.day_of_mon=31; ds.hour=21; ds.min=40; ds.sec=5;
    if (!ClockSet(&ds)) RtSay("not set");
    RtShow("set");
    SetClockUTC;
    RtShow("off");
    SetClockUTC;
    RtShow("on");
    f=&NtpAsk;
    *f(U16 *)=0xB848;	//Jump to our own
    *(f+2)(I64 *)=&RtAsk;
    *(f+10)(U16 *)=0xE0FF;
    keep_up=net.up;
    keep_ip=net.ip;
    net.up=TRUE;
    net.ip=0x0A00020F;
    if (!NetTime(TRUE)) RtSay("no net time");
    net.up=keep_up;
    net.ip=keep_ip;
    RtShow("net");
  }
  RtSay("END");
  Spawn(&RtEnd,NULL,"RtEnd");
  User("SetClockOpen(0);\n");
}
RtMain;
'''


def start(image, name, base, utc, out):
    with tempfile.TemporaryDirectory(dir=ROOT / "build") as d:
        folder = Path(d)
        net = int(dt.datetime(2027, 11, 7, 6, 30, tzinfo=UTC).timestamp())
        raw, c = st.boot_disk(image, folder, PROGRAM.replace("NETUTC", str(net)))
        old = sv.run("mtype", "-i", c, "::/etc/Settings.TXT", ok=False)
        sv.run("mmd", "-i", c, "::/etc", ok=False)
        sv.run("mcopy", "-o", "-i", c, "-", "::/etc/Settings.TXT", data=old + (b"clock_utc=1\n" if utc else b""))
        text, _ = st.vm(folder, st.sata(raw) + ["-rtc", f"base={base}"], 200,
                        lambda: sv.run("mtype", "-i", c, "::/Home/StOut.TXT", ok=False).decode("latin-1"))
        if (folder / "end.ppm").exists():
            shutil.copyfile(folder / "end.ppm", out / f"{name}.ppm")
    return text, text.partition("LOG\n")[2][:2000] or "no log at the start"


def main():
    image, bad = Path(sys.argv[1]).resolve(), 0
    out = ROOT / "build/rtc"
    out.mkdir(parents=True, exist_ok=True)

    def say(ok, what, more=""):
        nonlocal bad
        bad += not ok
        print("ok  " if ok else "FAIL", what, "" if ok else str(more)[-700:], flush=True)

    def got(text, what):
        m = re.search(rf"^{what} shown (\S+ \S+) chip (\S+ \S+)$", text, re.M)
        return (m[1], "20" + m[2]) if m else ("", "")

    def near(a, b):
        try:
            return 0 <= (dt.datetime.fromisoformat(a) - dt.datetime.fromisoformat(b)).total_seconds() <= 240
        except ValueError:
            return False

    for name, base, utc, want in (("local", "2027-01-15T12:00:00", False, "2027-01-15 12:00"),
                                  ("winter", "2027-01-15T02:00:00", True, "2027-01-14 21:00"),
                                  ("summer", "2027-07-15T12:00:00", True, "2027-07-15 08:00")):
        text, log = start(image, name, base, utc, out)
        shown, chip = got(text, "start")
        say(near(shown, want) and near(chip, base), f"{name}: the chip says {chip}, shown is {shown}", text or "no answer")
        first = re.search(r"^(\d{4}-\d\d-\d\d \d\d:\d\d):\d\d .*Start ", log, re.M)
        say(first and near(first[1], want), f"{name}: the log's first line has the same time", log)
        if name != "winter":
            continue
        rows = [[int(x) for x in m.split()] for m in re.findall(r"^S (.*)$", text, re.M)]
        wrong = []
        for y, mon, t, there, back in rows:
            at = dt.datetime(y, mon, 1) + dt.timedelta(minutes=t)
            real = at.replace(tzinfo=UTC).astimezone(NY)
            right = int((real.replace(tzinfo=None) - dt.datetime(y, mon, 1)).total_seconds()) // 60
            if there != right or back != (t - 60 if real.fold else t):
                wrong.append((y, mon, t, there, right, back))
        say(len(rows) == 15 * 2 * 16 * 48 and not wrong, f"sums: {len(rows)} times there and back as in Python", wrong[:5])
        for what, a, b in (("set", "2027-12-31 21:40", "2028-01-01 02:40"), ("off", "2027-12-31 21:40", "2027-12-31 21:40"),
                           ("on", "2027-12-31 21:40", "2028-01-01 02:40"), ("net", "2027-11-07 01:30", "2027-11-07 06:30")):
            shown, chip = got(text, what)
            say(near(shown, a) and near(chip, b), f"{what}: shown {shown}, in the chip {chip}", text[-500:])
    return int(bool(bad))


if __name__ == "__main__":
    sys.exit(main())
