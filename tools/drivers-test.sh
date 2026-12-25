#!/usr/bin/env bash
# Test drivers/ in the TempleDrivers VM, once per sound card. Runs on the Arch laptop.
# Copy drivers/ to ~/drivers-src first. CARDS="sb16" tests only one card.
cd ~/Projects/templeos; V=TempleDrivers
rm -rf drvdisc; mkdir drvdisc; mv ~/drivers-src drvdisc/Drivers
python3 redsea_iso.py build drivers.iso drvdisc
if ! VBoxManage showvminfo $V >/dev/null 2>&1; then
  VBoxManage clonevm TempleOS --snapshot rebuilt-stock --mode machine --name $V --register --basefolder ~/Projects/templeos/vm 2>&1 | tail -1
fi
VBoxManage controlvm $V poweroff >/dev/null 2>&1; sleep 2
k(){ VBoxManage controlvm $V keyboardputstring "$1"; sleep 1; VBoxManage controlvm $V keyboardputscancode 1c 9c; sleep ${2:-2}; }
VBoxManage storageattach $V --storagectl IDE --port 1 --device 0 --type dvddrive --medium $PWD/drivers.iso
for card in ${CARDS:-sb16 ac97}; do
  VBoxManage modifyvm $V --audio-driver null --audio-controller $card --audio-enabled on --audio-out on || exit 1
  VBoxManage startvm $V --type headless | tail -1; sleep 6
  VBoxManage controlvm $V keyboardputstring 1; sleep 16
  VBoxManage controlvm $V keyboardputstring n; sleep 3
  k "DocClear;Dir(\"T:/Drivers\");" 2
  k 'Adam("#include \"T:/Drivers/MakeDrivers\";");' 6
  k 'DocClear;HwRep;' 3
  VBoxManage controlvm $V screenshotpng drv-$card.png
  VBoxManage controlvm $V poweroff >/dev/null 2>&1; sleep 3
done
magick drv-sb16.png drv-ac97.png +append drv.png 2>/dev/null; ls -l drv*.png
