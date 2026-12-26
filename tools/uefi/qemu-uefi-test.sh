#!/bin/bash
# Boot a TempleOS image under UEFI (OVMF) in QEMU on linuxbox, USB stick only.
#   tools/uefi/qemu-uefi-test.sh [image-on-linuxbox] [menu-key] [seconds]
# Adds EFI/BOOT/BOOTX64.EFI to partition 1 of a copy, boots it, screenshots,
# then prints BootLog.TXT from the copy.
set -euo pipefail
IMG=${1:-Projects/templeos/img.raw}
KEY=${2:-1}
WAIT=${3:-150}
OUT=${OUT:-$HOME/templeos-images}
D=$(cd "$(dirname "$0")" && pwd)
scp -q "$D"/efi.h "$D"/loader.c "$D"/tramp.S "$D"/build.sh linuxbox:Projects/templeos/uefi/
ssh -o BatchMode=yes linuxbox "set -e; sh ~/Projects/templeos/uefi/build.sh >/dev/null
[ -f /tmp/qm.pid ] && kill \$(cat /tmp/qm.pid) 2>/dev/null; sleep 1; rm -f /tmp/qm.sock
cp ~/$IMG \$HOME/Projects/templeos/uefi-run.raw; cp /usr/share/OVMF/x64/OVMF_VARS.4m.fd /tmp/uefi-vars.fd
sudo mkdir -p /mnt/u; sudo mount -o loop,offset=32256 \$HOME/Projects/templeos/uefi-run.raw /mnt/u
sudo mkdir -p /mnt/u/EFI/BOOT; sudo cp ~/Projects/templeos/uefi/BOOTX64.EFI /mnt/u/EFI/BOOT/; sudo umount /mnt/u
qemu-system-x86_64 -accel tcg -cpu qemu64,vendor=GenuineIntel -m 4097 -smp 4 \
  -drive if=pflash,format=raw,readonly=on,file=/usr/share/OVMF/x64/OVMF_CODE.4m.fd \
  -drive if=pflash,format=raw,file=/tmp/uefi-vars.fd \
  -pidfile /tmp/qm.pid -display none -monitor unix:/tmp/qm.sock,server,nowait -daemonize \
  -device qemu-xhci,id=xhci -drive if=none,id=stick,file=\$HOME/Projects/templeos/uefi-run.raw,format=raw \
  -device usb-storage,bus=xhci.0,drive=stick,bootindex=1 -serial file:/tmp/userial.log -debugcon file:/tmp/uovmf.log -global isa-debugcon.iobase=0x402
mon() { echo \"\$1\" | socat - UNIX-CONNECT:/tmp/qm.sock >/dev/null; }
sleep 14; mon 'screendump /tmp/umenu.png -f png'
mon 'sendkey $KEY'
sleep $WAIT; mon 'screendump /tmp/uboot.png -f png'
mon quit; sleep 2
sudo mount -o ro,loop,offset=32256 \$HOME/Projects/templeos/uefi-run.raw /mnt/u && cat /mnt/u/BootLog.TXT || true; sudo umount /mnt/u"
scp -q linuxbox:/tmp/umenu.png "$OUT/uefi-menu.png"
scp -q linuxbox:/tmp/userial.log "$OUT/uefi-serial.log"; scp -q linuxbox:/tmp/uovmf.log "$OUT/uefi-ovmf.log"
scp -q linuxbox:/tmp/uboot.png "$OUT/uefi-$KEY.png"
echo "screens: $OUT/uefi-menu.png $OUT/uefi-$KEY.png"
