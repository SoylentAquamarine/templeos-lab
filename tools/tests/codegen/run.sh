#!/bin/bash
# The machine-code safety test (docs/SQLITE-CALICO-C.md section 1.1): the old source and the old
# kernel, only the compiler changed; the same programs must give the same code.
#
#   tools/tests/codegen/run.sh base IMAGE
#       Dump what IMAGE's own compiler makes into build/sq/codegen-base/.
#   tools/tests/codegen/run.sh check IMAGE COMPILER.BIN.Z OpCodes.DD[.Z] [OUTDIR]
#       The same with only those two files replaced, and compare with the base.
#
# IMAGE: a finished build tagged by vm.sh base. FULL=1: compile the kernel too (both runs).
# PAD=n: take n bytes of code heap first, to test the test.
# BASE= names another base folder, NAME= another VM name.
#
# Run time, measured 30 December 2026 on the ThinkStation: about 60 s for base and for check
# (about 115 s each with two running at once), about 65 s with FULL=1. 453 files, 3849
# functions, 2.1 MB of code. 72 of the files don't compile alone; both sides must then give
# the same errors.
# Left out (reasons in skip.txt): Adam/Opt/Boot/ (11 files), Drivers/MakeDrivers.HC,
# Examples/Asm/AsmAndC1-3.HC, Examples/Directives.HC.
#
# FULL=1 fails at present, also base against base: beside the compile time, kernel_rev and
# calicos_ver (Kernel/BlkDev/DskNVMe.HC) each have 8 bytes behind their string that differ in
# every run. The compiler's initialiser reads past the string into the next heap block. A
# failure listing only those (two 8-byte spots) and the compile time is this.
#
# Before trusting a change to this test, try it on itself: base against base must give no
# difference, also with PAD=1000000, and a compiler with a deliberate change (an extra NOP in
# ICAndAnd, BackB.HC) must fail.
set -u
here=$(cd "$(dirname "$0")" && pwd)
top=$(cd "$here/../../.." && pwd)
work=${SQ_WORK:-$top/build/sq}
base=${BASE:-$work/codegen-base}
full=${FULL:-0} pad=${PAD:-0}
export MTOOLS_SKIP_CHECK=1

usage() { sed -n 2,28p "$0"; exit 2; }
mode=${1:-}
case $mode in
  base)  [ $# = 2 ] || usage; image=$2; out=$base;;
  check) [ $# -ge 4 ] || usage; image=$2; out=${5:-$work/codegen-check}
         [ -f "$base/SafeDump.BIN" ] || { echo "no base dump: run.sh base IMAGE first" >&2; exit 2; };;
  *) usage;;
esac
mkdir -p "$out" || exit 2
out=$(cd "$out" && pwd) || exit 2
# Old results must not pass for new ones.
for f in SafeDump.BIN SafeC.BIN.Z SafeK.BIN serial.txt; do
  rm -f "${out:?}/$f"
done

extra=()
if [ "$mode" = check ]; then
  compiler=$3 opcodes=$4
  case $opcodes in
    *.Z) cp "$opcodes" "$out/OpCodes.DD.Z" || exit 2;;
    *) python3 -I -c '
import sys; sys.path.insert(0, sys.argv[1])
from calicos_compress import compress
open(sys.argv[3], "wb").write(compress(open(sys.argv[2], "rb").read()))' \
         "$top/tools" "$opcodes" "$out/OpCodes.DD.Z" || exit 2;;
  esac
  extra=(-in "$compiler" /System/Compiler/Compiler.BIN.Z -in "$out/OpCodes.DD.Z" /System/Compiler/OpCodes.DD.Z)
  cp "$base/files.txt" "$out/files.txt" || exit 2	# the same files as the base
else
  # Every .HC file of these folders, less skip.txt.
  { (cd "$top/src" && find Programs Games System/Adam System/Network System/Drivers System/Settings \
      System/Desktop System/Ring3 -name '*.HC')
    (cd "$top/attic" && find Examples -name '*.HC' | sed 's|^|Programs/|')	# put in below
  } | LC_ALL=C sort > "$out/all.txt"
  python3 -I - "$out/all.txt" "$here/skip.txt" > "$out/files.txt" <<'PY' || exit 2
import sys
files = open(sys.argv[1]).read().split()
skip = {}
for line in open(sys.argv[2]):
    path, _, why = line.partition('#')
    if path.strip():
        assert why.strip(), 'skip.txt: no reason for ' + path
        skip[path.strip()] = why.strip()
used = set()
for f in files:
    hit = [p for p in skip if f == p or p.endswith('/') and f.startswith(p)]
    used.update(hit)
    if not hit:
        print('/' + f)
assert used == set(skip), 'skip.txt: matches nothing: %s' % (set(skip) - used)
PY
fi
# The examples are part of what is compiled, though no longer of the image.
python3 -B "$top/tools/tests/attic.py" "$image" "$out/with-examples.raw" || exit 2
image=$out/with-examples.raw
echo "codegen: $(wc -l < "$out/files.txt") files, FULL=$full PAD=$pad"

{ echo "#define SD_FULL $full"; echo "#define SD_PAD $pad"; cat "$here/SafeDump.HC"; } > "$out/Job.HC"
outs=(-out /Temp/SafeDump.BIN "$out/SafeDump.BIN" -out /Temp/SafeC.BIN.Z "$out/SafeC.BIN.Z")
limit=300
[ "$full" = 1 ] && { outs+=(-out /Temp/SafeK.BIN "$out/SafeK.BIN"); limit=600; }
vm=${NAME:-codegen-$mode}

# The terminal's text of this job holds the errors of files that don't compile alone, which is
# expected, so vm.sh's exit code (it fails on any ERROR) can't be used: check the serial port
# and the results here.
"$here/../sqlite/vm.sh" run "$vm" "$image" "$out/Job.HC" "${extra[@]}" \
  -in "$out/files.txt" /Temp/SafeList.TXT "${outs[@]}" -t "${LIMIT:-$limit}" > "$out/vm.log" 2>&1
grep "^vm.sh: sq-\|no SQ-DONE\|wasn't made\|stopped by itself" "$out/vm.log"
cp "$work/$vm.serial" "$out/serial.txt"
for f in SafeDump.BIN SafeC.BIN.Z; do
  [ -s "$out/$f" ] || { echo "codegen: no $f; last: $(grep -a SD-FILE "$out/serial.txt" | tail -1)"; exit 1; }
done
grep -aq "^SQ-DONE 1" "$out/serial.txt" || { echo "codegen: the job didn't finish"; exit 1; }

[ "$mode" = base ] && { echo "codegen: base saved in $out"; exit 0; }
python3 -I "$here/compare.py" "$base" "$out"
