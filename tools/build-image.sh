#!/bin/bash
# Build the bootable TempleOS image from a clean main, in one pass.
# Run from the repo root in Git Bash on the Windows host:
#   tools/build-image.sh            # plain kernels (no beeps)
#   DIAG=1 tools/build-image.sh     # diagnostic HP kernels (beep ladder)
# Result: $OUT/templeos-<commit>.raw, then run tools/write-stick.ps1 elevated.
# Uses linuxbox VMs: TempleStorage (build) and TempleHP (SATA+NVMe test).
set -euo pipefail
cd "$(git rev-parse --show-toplevel)"
DIAG=${DIAG:-0}
OUT=${OUT:-$HOME/templeos-images}
R=Projects/templeos
mkdir -p "$OUT"

[ "$(git branch --show-current)" = main ] || { echo "not on main"; exit 1; }
[ -z "$(git status --porcelain)" ] || { echo "uncommitted changes: commit first"; exit 1; }
REV=$(git rev-parse --short HEAD)
echo "== building from main $REV (DIAG=$DIAG)"

ssh() { command ssh -o BatchMode=yes linuxbox "$@"; }
type_line() { # type_line WAIT  (line on stdin), screenshot to $OUT/last.png
  ssh "sh ~/$R/tstype.sh $1" && command scp -q linuxbox:/tmp/tsx.png "$OUT/last.png"
}

echo "== 1. kernel overlay"
command scp -q tools/tstype.sh tools/nvme-test/kernel_overlay.py tools/nvme-test/DskNVMe.HC tools/nvme-test/DskUsb.HC linuxbox:$R/
ssh "mkdir -p ~/$R/uefi"; command scp -q tools/uefi/efi.h tools/uefi/loader.c tools/uefi/tramp.S tools/uefi/build.sh linuxbox:$R/uefi/
ssh "cd ~/$R && rm -rf ovl && DIAG=$DIAG python3 kernel_overlay.py upstream ovl >/dev/null"
rm -rf "$OUT/ovl"; command scp -q -r linuxbox:$R/ovl "$OUT/ovl"

echo "== 2. one disc: overlay + desktop + drivers + network"
command scp -q linuxbox:$R/upstream/Doc/Welcome.DD "$OUT/Welcome.DD"
python tools/build_reader.py C:/Windows/Fonts/arial.ttf "$OUT/Welcome.DD" "$OUT/main.ISO" \
  --bold C:/Windows/Fonts/arialbd.ttf --main-source . --extra "$OUT/ovl"
command scp -q "$OUT/main.ISO" linuxbox:$R/main.ISO

echo "== 3. restore build disk from baseline, boot, stage overlay"
ssh "cd ~/$R; VBoxManage controlvm TempleHP poweroff >/dev/null 2>&1; VBoxManage controlvm TempleStorage poweroff >/dev/null 2>&1; sleep 3
VBoxManage storageattach TempleStorage --storagectl IDE --port 0 --device 0 --medium none
VBoxManage closemedium disk vm/TempleStorage/system.vdi --delete >/dev/null 2>&1
VBoxManage convertfromraw baseline.raw vm/TempleStorage/system.vdi --format VDI >/dev/null
VBoxManage storageattach TempleStorage --storagectl IDE --port 0 --device 0 --type hdd --medium ~/$R/vm/TempleStorage/system.vdi
VBoxManage storageattach TempleStorage --storagectl IDE --port 1 --device 0 --type dvddrive --medium ~/$R/main.ISO
VBoxManage startvm TempleStorage --type headless >/dev/null; sleep 6
VBoxManage controlvm TempleStorage keyboardputstring 1; sleep 70
VBoxManage controlvm TempleStorage keyboardputstring n; sleep 2"
printf '%s' 'DocClear;DskChg(84);#include "T:/StageC"' | type_line 6
printf '%s' '#include "T:/StageD"' | type_line 6

echo "== 4. install desktop, drivers, network on C and D"
for D in C D; do
  for d in Drivers Settings Net Help; do
    printf '%s' "CopyTree(\"T:/$d\",\"$D:/Home/$d\");" | type_line 6
  done
  printf '%s' "Copy(\"T:/Home/Classic.HC\",\"$D:/Home/Classic.HC\");" | type_line 4
  printf '%s' "Copy(\"T:/Home/BootLog.HC\",\"$D:/Home/BootLog.HC\");" | type_line 4
done

[ "${STOP:-}" = 4 ] && { echo "stopped after step 4"; exit 0; }

echo "== 5. reboot: Adam compiles the new boot loaders at startup"
ssh "V=TempleStorage; VBoxManage controlvm \$V reset; sleep 6; VBoxManage controlvm \$V keyboardputstring 1; sleep 75
VBoxManage controlvm \$V keyboardputstring n; sleep 2"

echo "== 6. kernels: C standard (graphics, all CPUs), D safe (text, 1 CPU); boot menu"
printf '%s' 'DocClear;CTask *st=User;XTalk(st,"BootHDIns(67);\n\nB\n0x20000\nC\np1\nTp2\n\n\n\n");' | type_line 100
cp "$OUT/last.png" "$OUT/kernel-C.png"
printf '%s' 'DocClear;CTask *st2=User;XTalk(st2,"BootHDIns(68);\n\nB\n0x20000\nC\np1\nTp2\n\n\nTextMode\nNoMP\n\n");' | type_line 100
cp "$OUT/last.png" "$OUT/kernel-D.png"
printf '%s' 'DocClear;BootMHDIns(67);' | type_line 10
cp "$OUT/last.png" "$OUT/menu-ins.png"
for D in C D; do
  printf '%s' "Copy(\"T:/Home/Once.HC\",\"$D:/Home/Once.HC.Z\");" | type_line 4
done

echo "== 6b. boot each menu option"
for o in 1 2 3; do
  ssh "V=TempleStorage; VBoxManage controlvm \$V reset; sleep 6; VBoxManage controlvm \$V screenshotpng /tmp/menu.png; VBoxManage controlvm \$V keyboardputstring $o; sleep 90; VBoxManage controlvm \$V screenshotpng /tmp/opt$o.png"
  command scp -q linuxbox:/tmp/opt$o.png "$OUT/option$o.png"
done
command scp -q linuxbox:/tmp/menu.png "$OUT/menu.png"
cp "$OUT/option1.png" "$OUT/desktop.png"

echo "== 7. export image"
ssh "cd ~/$R; VBoxManage controlvm TempleStorage poweroff >/dev/null 2>&1; sleep 3; rm -f img.raw
VBoxManage clonemedium disk vm/TempleStorage/system.vdi ~/$R/img.raw --format RAW >/dev/null 2>&1
# UEFI boot: EFI/BOOT/BOOTX64.EFI on partition C (LBA 63)
sh uefi/build.sh >/dev/null; sudo mkdir -p /mnt/u; sudo mount -o loop,offset=32256 img.raw /mnt/u
sudo mkdir -p /mnt/u/EFI/BOOT; sudo cp uefi/BOOTX64.EFI /mnt/u/EFI/BOOT/; sudo umount /mnt/u
sha256sum img.raw" | tee "$OUT/templeos-$REV.sha256"

echo "== 8. boot test in TempleHP (no IDE, SATA + NVMe like the HP)"
ssh "cd ~/$R; V=TempleHP; VBoxManage storageattach \$V --storagectl SATA --port 0 --device 0 --medium none
VBoxManage closemedium disk vm/TempleHP/key.vdi --delete >/dev/null 2>&1
VBoxManage convertfromraw img.raw vm/TempleHP/key.vdi --format VDI >/dev/null
VBoxManage storageattach \$V --storagectl SATA --port 0 --device 0 --type hdd --medium ~/$R/vm/TempleHP/key.vdi
VBoxManage startvm \$V --type headless >/dev/null; sleep 6; VBoxManage controlvm \$V keyboardputstring 1; sleep 75
VBoxManage controlvm \$V screenshotpng /tmp/hp.png; VBoxManage controlvm \$V poweroff" >/dev/null 2>&1
command scp -q linuxbox:/tmp/hp.png "$OUT/templehp.png"

echo "== 9. download"
ssh "cd ~/$R && gzip -1 -c img.raw" | python -c "import gzip,shutil,sys;shutil.copyfileobj(gzip.GzipFile(fileobj=sys.stdin.buffer),open(sys.argv[1],'wb'),16<<20)" "$OUT/templeos-$REV.raw"
python -c "import hashlib,sys;h=hashlib.sha256();f=open(sys.argv[1],'rb');[h.update(b) for b in iter(lambda:f.read(16<<20),b'')];print(h.hexdigest())" "$OUT/templeos-$REV.raw"
echo "== done: $OUT/templeos-$REV.raw  (check kernel-C/D.png, desktop.png, templehp.png)"
