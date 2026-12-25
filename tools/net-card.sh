#!/usr/bin/env bash
# Plug a virtual Intel PRO/1000 card into the TempleDrivers VM and check that its driver finds it.
# The card sits on an internal VirtualBox network with nothing else on it: no laptop, no home
# network, no internet. Runs on the Arch laptop. Copy drivers/ to ~/drivers-src first.
cd ~/Projects/templeos || exit 1
V=TempleDrivers
rm -rf drvdisc; mkdir drvdisc; cp -r ~/drivers-src drvdisc/Drivers; cp -r ~/settings-src drvdisc/Settings; cp -r ~/help-src drvdisc/Help; python3 redsea_iso.py build drivers.iso drvdisc >/dev/null || exit 1
systemctl --user stop temple-drivers-gui 2>/dev/null
VBoxManage controlvm $V poweroff >/dev/null 2>&1; sleep 3
VBoxManage modifyvm $V --nic1 intnet --intnet1 temple-test --nic-type1 82540EM --cable-connected1 on --audio-driver pulse --audio-controller ac97
VBoxManage storageattach $V --storagectl IDE --port 1 --device 0 --type dvddrive --medium $PWD/drivers.iso
VBoxManage startvm $V --type headless | tail -1; sleep 6
VBoxManage controlvm $V keyboardputstring 1; sleep 16; VBoxManage controlvm $V keyboardputstring n; sleep 3
k(){ VBoxManage controlvm $V keyboardputstring "$1"; sleep 1; VBoxManage controlvm $V keyboardputscancode 1c 9c; sleep "$2"; }
k 'Adam("#include \"T:/Drivers/MakeDrivers\";");' 7; k 'DocClear;HwRep;' 3
VBoxManage controlvm $V screenshotpng net-card.png
echo "VirtualBox says:"; VBoxManage showvminfo $V | grep -E '^NIC 1:'
