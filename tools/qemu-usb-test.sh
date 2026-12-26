#!/bin/bash
# Boot the built image the way the HP does: from a USB stick on an xHCI
# controller, USB keyboard, no IDE disk. Run from the repo root in Git Bash
# after tools/build-image.sh (it uses linuxbox:~/Projects/templeos/img.raw).
#   tools/qemu-usb-test.sh [menu-key] [seconds]
# Screenshots: $OUT/qemu-menu.png, $OUT/qemu-<key>*.png, BootLog.TXT. Boots a copy (/tmp/qtest.raw).
set -euo pipefail
KEY=${1:-1}
WAIT=${2:-150}
OUT=${OUT:-$HOME/templeos-images}
R=Projects/templeos
# HP-like memory (E820 top not 2 MB aligned) and several cores. KBD=0 drops
# usb-kbd (SeaBIOS + usb-kbd breaks the graphics kernel's 16-bit start in QEMU).
CPU=${CPU:--cpu qemu64,vendor=GenuineIntel -m 4097 -smp 4}
MSDEV="-device usb-mouse,bus=xhci.0"; [ "${MS:-1}" = 0 ] && MSDEV=
KBDDEV="-device usb-kbd,bus=xhci.0"; [ "${KBD:-1}" = 0 ] && KBDDEV=
ssh() { command ssh -o BatchMode=yes linuxbox "$@"; }
ssh "cd ~/$R; [ -f /tmp/qm.pid ] && kill \$(cat /tmp/qm.pid) 2>/dev/null; sleep 1; rm -f /tmp/qm.sock
cp img.raw /tmp/qtest.raw
qemu-system-x86_64 -name templeusb -accel kvm -accel tcg $CPU \
  -pidfile /tmp/qm.pid -display none -monitor unix:/tmp/qm.sock,server,nowait -daemonize \
  -device qemu-xhci,id=xhci -drive if=none,id=stick,file=/tmp/qtest.raw,format=raw \
  -device usb-storage,bus=xhci.0,drive=stick,bootindex=1 $KBDDEV $MSDEV
mon() { echo \"\$1\" | socat - UNIX-CONNECT:/tmp/qm.sock >/dev/null; }
sleep 12; mon 'screendump /tmp/qmenu.png -f png'
mon 'sendkey $KEY'
sleep $WAIT; mon 'screendump /tmp/qboot.png -f png'
mon 'sendkey ret'; sleep 3
for k in shift-d r v shift-r e p semicolon ret; do mon \"sendkey \$k\"; done
sleep 5; mon 'screendump /tmp/qkbd.png -f png'
for i in 1 2 3 4 5; do mon 'mouse_move 40 30'; sleep 0.3; done
sleep 2; mon 'screendump /tmp/qms.png -f png'
sleep ${LOGWAIT:-90}
mon quit"
command scp -q linuxbox:/tmp/qmenu.png "$OUT/qemu-menu.png"
command scp -q linuxbox:/tmp/qboot.png "$OUT/qemu-$KEY.png"
command scp -q linuxbox:/tmp/qkbd.png "$OUT/qemu-$KEY-kbd.png"
command scp -q linuxbox:/tmp/qms.png "$OUT/qemu-$KEY-ms.png"
ssh "sudo mkdir -p /mnt/q; sudo mount -o ro,loop,offset=32256 /tmp/qtest.raw /mnt/q && cat /mnt/q/BootLog.TXT; sudo umount /mnt/q" > "$OUT/qemu-$KEY-bootlog.txt" 2>&1 || true
echo "screens in $OUT: qemu-menu.png qemu-$KEY.png qemu-$KEY-kbd.png"
