# How the disk drivers wait

SATA and NVMe wait with `DskRest` (Kernel/BlkDev/DskNVMe.HC). It counts its own steps and the timer's ticks, and takes
what is more. It doesn't ask the clock `tS`. At the end of the time the driver looks at the disk once more.

Why: on the MacBook a good disk was closed for writing at 1717.986 s after the start, because of one odd value of the
clock. The lower half of its 25 MHz counter starts again every 171.799 s, the tenth time at 1717.987 s.
`HPET()` now reads the counter in halves, and `SysTimerRead` no longer goes back. `tools/tests/clock_vm.py` tests all this.

IDE (DskATA.HC) and USB (DskUsb.HC, DskUsbL.HC) give the end of a wait in seconds of `DskNow`: the timer's ticks. IDE counts
its steps too, for when interrupts are off. USB counts steps instead of time until the desktop runs. A key that is held
down still repeats by `tS`: nothing is lost there.

`Busy()` worked out its end once from the clock. One reading that was too high at that moment made it wait 43 s (2^32 steps
at 100 MHz), also in the first 2 ms of a disk wait. Now it adds up the steps from one reading to the next. A step back, or
one of more than 10 ms, isn't counted. A reading that is less than 10 ms too high can still end it that much too early.
virtio-blk and `DrvsFlushAll` (shutdown) count the timer's ticks. `clock_vm.py busy virtio` tests it.

`tS` and `LogTime` take their time from `HPETSure()`: a reading that is more than 1/16 s away from where the ticks say it is
is read again, up to 8 times. When none fits, the ticks are wrong (interrupts were off, a virtual machine stood still), and two
readings that agree are believed. It costs 17 ns; the chip itself takes a microsecond or more. Without ticks and with more
than 7 wrong readings in a row it can still be wrong, until the next good one. `clock_vm.py time hz` tests it.

A task can be ended in the middle of a flush. The next command waits for the one that it left behind (`AhciIdle`, `NVKIdle`).
`clock_vm.py ended endednvme` tests it.

## USB sticks and the flush command

A flush orders the stick to put down for good what it still holds in its own memory.

- The stick says that it doesn't know the command (sense key 5): it isn't asked again. Only the log says so.
- It confirmed a flush once, and a later one fails: nothing more is written to it, as with the other disks.
- Its medium or the stick is broken (3, 4), or it was reset or changed (6 with 28 or 29): the same, also if it never
  confirmed one.
- Anything else, from a stick that never confirmed one: it stays writable and is asked again at each flush. The first
  one that works counts for all that was written before. Until then the disk has `BDF_FLUSH_UNSURE`: a window says it once, the
  shutdown waits 10 seconds for it and its line in the log has "(it doesn't confirm)", and `SlotFlush` (updates, test worker) writes one line.
- It hangs twice at the start: it isn't asked again, and has `BDF_FLUSH_UNSURE` from its first write on.

The flag and the window come only when something was written to the stick.

Why not closed: some cheap sticks may answer nonsense to a command they don't know, and can be written well. No such stick was
at hand.
